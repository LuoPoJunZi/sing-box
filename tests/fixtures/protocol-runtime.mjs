// Real-core regression traffic only. All targets, resolvers and listeners are
// owned by the parent fixture and bound to loopback; no production files used.
import assert from 'node:assert/strict';
import { randomBytes, createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import net from 'node:net';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

class Reader {
    constructor(socket) {
        this.buffer = Buffer.alloc(0); this.queue = []; this.error = null;
        socket.on('data', chunk => { this.buffer = Buffer.concat([this.buffer, chunk]); this.flush(); });
        const end = error => { this.error = error instanceof Error ? error : new Error('Unexpected socket EOF'); this.flush(); };
        socket.on('error', end); socket.on('end', end); socket.on('close', end);
    }
    flush() {
        while (this.queue.length) {
            const item = this.queue[0];
            if (this.buffer.length >= item.size) {
                this.queue.shift(); const bytes = this.buffer.subarray(0, item.size);
                this.buffer = this.buffer.subarray(item.size); item.resolve(bytes);
            } else if (this.error) { this.queue.shift(); item.reject(this.error); }
            else break;
        }
    }
    read(size) { return new Promise((resolve, reject) => { this.queue.push({ size, resolve, reject }); this.flush(); }); }
}
function portBytes(port) { const bytes = Buffer.alloc(2); bytes.writeUInt16BE(port); return bytes; }
function frame(opcode, payload, final = true) {
    const mask = randomBytes(4), body = Buffer.from(payload);
    const header = body.length < 126 ? Buffer.from([(final ? 0x80 : 0) | opcode, 0x80 | body.length])
        : Buffer.concat([Buffer.from([(final ? 0x80 : 0) | opcode, 0xfe]), portBytes(body.length)]);
    for (let i = 0; i < body.length; i++) body[i] ^= mask[i % 4];
    return Buffer.concat([header, mask, body]);
}
async function connected(own, port) {
    const socket = own(net.connect({ host: '127.0.0.1', port }));
    const reader = new Reader(socket);
    await new Promise((resolve, reject) => { socket.once('connect', resolve); socket.once('error', reject); });
    return { socket, reader };
}
async function stop(child) {
    if (child.exitCode !== null || child.signalCode !== null) return;
    await new Promise(resolve => { child.once('exit', resolve); child.kill(); });
}

export async function protocolRuntime(ctx) {
    const controller = new AbortController();
    let rejectFixture;
    const failure = new Promise((_, reject) => { rejectFixture = reject; });
    const timer = setTimeout(() => rejectFixture(new Error('Protocol regression timeout')), 35_000);
    try { await Promise.race([exercise({ ...ctx, fail: rejectFixture, signal: controller.signal }), failure]); }
    finally { controller.abort(); clearTimeout(timer); }
}

async function exercise(ctx) {
    const { dir, own, listen, unusedPort, run, start, ready } = ctx;
    const binary = process.env.SING_BOX_CORE_BIN;
    const echo = net.createServer(socket => { socket.on('error', () => {}); socket.pipe(socket); });
    const echoPort = await listen(echo);
    const seeds = Object.fromEntries(['VLESS-WS', 'VMess-WS'].map(name => [name, JSON.parse(readFileSync(join(dir, `${name}.json`), 'utf8')).inbounds[0]]));
    const boot = async (name, config, port) => {
        ctx.signal.throwIfAborted();
        const file = join(dir, `${name}.json`); writeFileSync(file, JSON.stringify(config));
        run(binary, ['check', '-c', file]);
        const child = start(binary, ['run', '-c', file]); await ready(child, port); return child;
    };
    const serverConfig = (seed, port, ws) => {
        const inbound = structuredClone(seed);
        inbound.listen = '127.0.0.1'; inbound.listen_port = port; inbound.multiplex = { enabled: true };
        delete inbound.tls;
        for (const user of inbound.users) delete user.flow;
        if (ws) inbound.transport = { type: 'ws', path: '/runtime' }; else delete inbound.transport;
        return { log: { level: 'error' }, inbounds: [inbound], outbounds: [{ type: 'direct' }] };
    };
    const roundtrip = async (port, index) => {
        const { socket, reader } = await connected(own, port);
        socket.write(Buffer.from([5, 1, 0])); assert.deepEqual(await reader.read(2), Buffer.from([5, 0]));
        socket.write(Buffer.concat([Buffer.from([5, 1, 0, 1, 127, 0, 0, 1]), portBytes(echoPort)]));
        assert.deepEqual(await reader.read(4), Buffer.from([5, 0, 0, 1])); await reader.read(6);
        const payload = Buffer.concat([Buffer.from(`stream-${index}:`), randomBytes(32 * 1024)]);
        socket.write(payload); assert.deepEqual(await reader.read(payload.length), payload); socket.destroy();
    };
    // One outer connection must carry independent simultaneous streams correctly.
    for (const name of ['VLESS-WS', 'VMess-WS']) {
        for (const protocol of ['smux', 'yamux', 'h2mux']) {
            const serverPort = await unusedPort(), clientPort = await unusedPort();
            const server = await boot(`mux-server-${name}-${protocol}`, serverConfig(seeds[name], serverPort, false), serverPort);
            let connections = 0;
            const relay = net.createServer(socket => {
                connections++;
                const upstream = own(net.connect({ host: '127.0.0.1', port: serverPort }));
                socket.on('error', () => upstream.destroy()); upstream.on('error', () => socket.destroy());
                socket.pipe(upstream).pipe(socket);
            });
            const relayPort = await listen(relay);
            const client = await boot(`mux-client-${name}-${protocol}`, { log: { level: 'error' },
                inbounds: [{ type: 'socks', listen: '127.0.0.1', listen_port: clientPort }],
                outbounds: [{ type: seeds[name].type, server: '127.0.0.1', server_port: relayPort, uuid: seeds[name].users[0].uuid,
                    multiplex: { enabled: true, protocol, max_connections: 1, max_streams: 32 } }] }, clientPort);
            for (let wave = 0; wave < 2; wave++) await Promise.all(Array.from({ length: 16 }, (_, index) => roundtrip(clientPort, wave * 16 + index)));
            assert.equal(connections, 1, 'Test did not reuse one multiplexed connection');
            await stop(client); await stop(server);
            console.log(`[upstream-protocol] PASS ${seeds[name].type}/${protocol}: 32 isolated streams over one outer connection`);
        }
    }

    const wsPort = await unusedPort();
    const wsServer = await boot('ws-control-server', serverConfig(seeds['VLESS-WS'], wsPort, true), wsPort);
    const { socket: ws, reader: wsReader } = await connected(own, wsPort);
    const key = randomBytes(16).toString('base64');
    ws.write(`GET /runtime HTTP/1.1\r\nHost: localhost\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ${key}\r\n\r\n`);
    let headers = Buffer.alloc(0);
    while (!headers.includes('\r\n\r\n')) { assert.ok(headers.length < 8192); headers = Buffer.concat([headers, await wsReader.read(1)]); }
    assert.match(headers.toString(), /^HTTP\/1\.1 101/);
    assert.ok(headers.toString().includes(createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64')));
    const payload = randomBytes(128 * 1024);
    const vless = Buffer.concat([Buffer.from([0]), Buffer.from(seeds['VLESS-WS'].users[0].uuid.replaceAll('-', ''), 'hex'),
        Buffer.from([0, 1]), portBytes(echoPort), Buffer.from([1, 127, 0, 0, 1]), payload]);
    const sending = (async () => {
        for (let offset = 0; offset < vless.length; offset += 2048) {
            ws.write(frame(offset === 0 ? 2 : 0, vless.subarray(offset, offset + 2048), offset + 2048 >= vless.length));
            ws.write(frame(9, Buffer.from('control'))); await delay(1);
        }
    })();
    let received = Buffer.alloc(0), pongs = 0;
    while (received.length < payload.length + 2 || pongs === 0) {
        const header = await wsReader.read(2); assert.equal(header[1] & 0x80, 0);
        const opcode = header[0] & 0xf;
        let length = header[1] & 0x7f;
        if (length === 126) length = (await wsReader.read(2)).readUInt16BE();
        else if (length === 127) { const large = (await wsReader.read(8)).readBigUInt64BE(); assert.ok(large <= 1024n * 1024n); length = Number(large); }
        assert.ok(length <= 1024 * 1024);
        const body = await wsReader.read(length);
        if (opcode === 10) { assert.equal(body.toString(), 'control'); pongs++; }
        else if (opcode === 9) ws.write(frame(10, body));
        else { assert.ok(opcode === 0 || opcode === 2, `Unexpected WS opcode ${opcode}`); received = Buffer.concat([received, body]); }
    }
    await sending; assert.deepEqual(received.subarray(0, 2), Buffer.from([0, 0])); assert.deepEqual(received.subarray(2), payload);
    ws.destroy(); await stop(wsServer);
    console.log('[upstream-protocol] PASS VLESS/WS: fragmented payload preserved with interleaved ping/pong');

    let upstreamQueries = 0, reused = false, pendingDns = 0, maxConcurrentDns = 0;
    const upstreamNames = new Set();
    const dnsOrigin = net.createServer(socket => {
        const reader = new Reader(socket); let count = 0;
        (async () => {
            while (!socket.destroyed) {
                const size = (await reader.read(2)).readUInt16BE(); const request = await reader.read(size);
                const labelSize = request[12]; const index = Number(request.subarray(13, 13 + labelSize).toString().slice(1));
                assert.ok(Number.isInteger(index) && index >= 0 && index < 128); upstreamQueries++; upstreamNames.add(index); if (++count > 1) reused = true;
                const header = Buffer.from(request.subarray(0, 12)); header.writeUInt16BE(0x8180, 2); header.writeUInt16BE(1, 6);
                const answer = Buffer.concat([Buffer.from([0xc0, 0x0c, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 127, 1, 0]), Buffer.from([index])]);
                const response = Buffer.concat([header, request.subarray(12), answer]);
                // Out-of-order replies stay whole; the fixture itself must never
                // interleave DNS frame prefixes and bodies from different queries.
                pendingDns++; maxConcurrentDns = Math.max(maxConcurrentDns, pendingDns);
                delay(index % 4).then(() => {
                    pendingDns--;
                    if (!socket.destroyed) socket.write(Buffer.concat([portBytes(response.length), response]));
                }).catch(ctx.fail);
            }
        })().catch(error => { if (!socket.destroyed && error.message !== 'Unexpected socket EOF') { ctx.fail(error); } });
    });
    const dnsOriginPort = await listen(dnsOrigin), dnsPort = await unusedPort();
    const dnsCore = await boot('dns-concurrency', { log: { level: 'error' },
        inbounds: [{ type: 'direct', tag: 'dns-in', listen: '127.0.0.1', listen_port: dnsPort, network: 'tcp' }],
        dns: { servers: [{ type: 'tcp', tag: 'fixture', server: '127.0.0.1', server_port: dnsOriginPort }], final: 'fixture', disable_cache: true },
        route: { rules: [{ inbound: ['dns-in'], action: 'hijack-dns' }] }, outbounds: [{ type: 'direct' }] }, dnsPort);
    const { socket: dns, reader: dnsReader } = await connected(own, dnsPort);
    for (let index = 0; index < 128; index++) {
        const header = Buffer.alloc(12); header.writeUInt16BE(index, 0); header.writeUInt16BE(0x100, 2); header.writeUInt16BE(1, 4);
        const labels = [`q${index}`, 'runtime', 'invalid'].flatMap(label => [Buffer.from([label.length]), Buffer.from(label)]);
        const query = Buffer.concat([header, ...labels, Buffer.from([0, 0, 1, 0, 1])]);
        dns.write(Buffer.concat([portBytes(query.length), query]));
    }
    const answers = new Set();
    for (let i = 0; i < 128; i++) {
        const size = (await dnsReader.read(2)).readUInt16BE(), answer = await dnsReader.read(size);
        const id = answer.readUInt16BE(0); assert.ok(id < 128 && !answers.has(id)); answers.add(id);
        assert.equal(answer.readUInt16BE(2) & 0xf, 0); assert.equal(answer.readUInt16BE(6), 1);
        assert.deepEqual(answer.subarray(-4), Buffer.from([127, 1, 0, id]));
    }
    assert.equal(upstreamNames.size, 128);
    assert.ok(upstreamQueries >= 128 && upstreamQueries <= 256, 'Unexpected DNS retry amplification');
    assert.ok(reused, 'DNS upstream connection reuse not exercised');
    assert.ok(maxConcurrentDns > 1, 'Concurrent upstream DNS queries not exercised');
    dns.destroy(); await stop(dnsCore);
    console.log(`[upstream-protocol] PASS TCP DNS: 128 pipelined queries matched to intact replies; upstream=${upstreamQueries}, max-concurrent=${maxConcurrentDns}, connection reuse verified`);
}
