import assert from 'node:assert/strict';
import test from 'node:test';
import { parseGoBuildInfo } from '../fixtures/go-build-info.mjs';

function string(value) {
    const bytes = Buffer.isBuffer(value) ? value : Buffer.from(value);
    let size = bytes.length;
    const prefix = [];
    do { prefix.push((size & 0x7f) | (size > 127 ? 0x80 : 0)); size = Math.floor(size / 128); } while (size);
    return Buffer.concat([Buffer.from(prefix), bytes]);
}
const modules = 'path\texample.com/fixture\nmod\texample.com/fixture\tv1.0.0\ndep\tgoogle.golang.org/grpc\tv1.83.2\nh1\tignored\ndep\tgithub.com/go-jose/go-jose/v4\tv4.1.6\n';
function fixture() {
    const header = Buffer.alloc(32);
    Buffer.from('\xff Go buildinf:', 'latin1').copy(header);
    header[14] = 8; header[15] = 2;
    const framed = Buffer.concat([Buffer.from('3077af0c9274080241e1c107e6d618e6', 'hex'), Buffer.from(modules), Buffer.from('f932433186182072008242104116d8f2', 'hex')]);
    return Buffer.concat([Buffer.from('MZ'), Buffer.alloc(62), header, string('go1.26.11'), string(framed)]);
}
test('PE/ELF inline build data and multi-byte varints', () => {
    const pe = fixture();
    assert.deepEqual(parseGoBuildInfo(pe), { version: 'go1.26.11', modules });
    const elf = Buffer.from(pe); elf.set([0x7f, 0x45, 0x4c, 0x46]);
    assert.equal(parseGoBuildInfo(elf).modules, modules);
});
test('random data, truncation, pointer-based headers and unsupported flags stay unknown', () => {
    const original = fixture();
    for (const bad of [Buffer.from('not an executable'), original.subarray(0, 90), original.subarray(0, -1)]) {
        assert.throws(() => parseGoBuildInfo(bad));
    }
    for (const flag of [0, 1, 6]) {
        const bytes = Buffer.from(original); bytes[79] = flag;
        assert.throws(() => parseGoBuildInfo(bytes));
    }
});
test('ambiguous valid headers, invalid framing and oversized lengths fail closed', () => {
    const first = fixture();
    const padding = Buffer.alloc((16 - first.length % 16) % 16);
    assert.throws(() => parseGoBuildInfo(Buffer.concat([first, padding, fixture().subarray(64)])));
    const broken = Buffer.from(first); broken[broken.length - 1] ^= 1;
    assert.throws(() => parseGoBuildInfo(broken));
    const oversized = Buffer.from(first); oversized.set([0xff, 0xff, 0xff, 0xff, 0x7f], 96);
    assert.throws(() => parseGoBuildInfo(oversized));
});
