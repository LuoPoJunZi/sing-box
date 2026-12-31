import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import net from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const binary = process.argv[2];
assert.ok(binary, 'Usage: node route-trailing-dot.mjs <sing-box>');
const dir = mkdtempSync(join(tmpdir(), 'sing-box-route-dot-'));
const sockets = new Set();
let origin;
let core;
let stderr = '';

function own(socket) {
    sockets.add(socket);
    socket.on('close', () => sockets.delete(socket));
    return socket;
}

function listen(server) {
    return new Promise((resolve, reject) => {
        server.once('error', reject);
        server.listen(0, '127.0.0.1', () => resolve(server.address().port));
    });
}

function connect(port) {
    return new Promise((resolve, reject) => {
        const socket = own(net.connect({ host: '127.0.0.1', port }));
        socket.once('connect', () => resolve(socket));
        socket.once('error', reject);
    });
}

async function waitForPort(port) {
    for (let attempt = 0; attempt < 100; attempt++) {
        if (core.exitCode !== null) throw new Error('sing-box exited before SOCKS listener was ready: ' + stderr);
        try {
            const socket = await connect(port);
            socket.destroy();
            return;
        } catch {
            await delay(50);
        }
    }
    throw new Error('sing-box SOCKS listener did not become ready');
}

function readBytes(socket, size) {
    return new Promise((resolve, reject) => {
        let data = Buffer.alloc(0);
        const onData = chunk => {
            data = Buffer.concat([data, chunk]);
            if (data.length >= size) {
                socket.off('data', onData);
                resolve(data);
            }
        };
        socket.on('data', onData);
        socket.once('error', reject);
        socket.once('close', () => {
            if (data.length < size) reject(new Error('SOCKS connection closed after ' + data.length + ' bytes'));
        });
    });
}

function readOptional(socket, milliseconds) {
    return new Promise(resolve => {
        let data = Buffer.alloc(0);
        const onData = chunk => { data = Buffer.concat([data, chunk]); };
        const timer = setTimeout(() => {
            socket.off('data', onData);
            resolve(data);
        }, milliseconds);
        socket.on('data', onData);
        socket.once('close', () => {
            clearTimeout(timer);
            socket.off('data', onData);
            resolve(data);
        });
    });
}

try {
    origin = net.createServer(socket => {
        own(socket);
        socket.on('data', () => socket.write('route-dot-ok\n'));
    });
    const originPort = await listen(origin);
    const socks = net.createServer();
    const socksPort = await listen(socks);
    socks.close();
    const config = {
        log: { level: 'error' },
        inbounds: [{ type: 'socks', listen: '127.0.0.1', listen_port: socksPort }],
        outbounds: [
            { type: 'direct', tag: 'direct' },
            { type: 'block', tag: 'block' }
        ],
        route: {
            rules: [
                { domain: ['localhost'], action: 'route', outbound: 'block' }
            ],
            final: 'direct'
        }
    };
    const configPath = join(dir, 'config.json');
    writeFileSync(configPath, JSON.stringify(config));
    core = spawn(binary, ['run', '-c', configPath], { stdio: ['ignore', 'ignore', 'pipe'], windowsHide: true });
    core.stderr.on('data', chunk => { stderr = (stderr + chunk).slice(-6000); });
    await waitForPort(socksPort);

    async function assertBlocked(targetName) {
        const socket = await connect(socksPort);
        socket.write(Buffer.from([0x05, 0x01, 0x00]));
        assert.deepEqual(await readBytes(socket, 2), Buffer.from([0x05, 0x00]));
        const target = Buffer.from(targetName);
        const request = Buffer.concat([
            Buffer.from([0x05, 0x01, 0x00, 0x03, target.length]), target,
            Buffer.from([originPort >> 8, originPort & 0xff])
        ]);
        socket.write(request);
        await readBytes(socket, 10);
        socket.write(Buffer.from('probe'));
        const body = await readOptional(socket, 500);
        assert.ok(!body.includes(Buffer.from('route-dot-ok')), targetName + ' reached the direct origin and bypassed the domain rule: ' + stderr);
        socket.destroy();
    }
    await assertBlocked('localhost');
    await assertBlocked('localhost.');

    console.log('[route-trailing-dot] ok');
} finally {
    for (const socket of sockets) socket.destroy();
    if (core && core.exitCode === null) core.kill();
    if (origin) origin.close();
    rmSync(dir, { recursive: true, force: true });
}
