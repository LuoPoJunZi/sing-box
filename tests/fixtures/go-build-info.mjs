// Development/CI only: read modern Go PE/ELF metadata without executing Go or
// the inspected binary. Format: go1.26.11/src/debug/buildinfo/buildinfo.go.
import { readFileSync, statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const magic = Buffer.from('\xff Go buildinf:', 'latin1');
const moduleStart = Buffer.from('3077af0c9274080241e1c107e6d618e6', 'hex');
const moduleEnd = Buffer.from('f932433186182072008242104116d8f2', 'hex');
const decoder = new TextDecoder('utf-8', { fatal: true });

export function parseGoBuildInfo(bytes) {
    const pe = bytes.subarray(0, 2).toString() === 'MZ';
    const elf = bytes.subarray(0, 4).equals(Buffer.from([0x7f, 0x45, 0x4c, 0x46]));
    if (!pe && !elf) throw new Error('Unsupported executable format; metadata unverified');
    const candidates = [];
    for (let offset = bytes.indexOf(magic); offset >= 0; offset = bytes.indexOf(magic, offset + magic.length)) {
        if (offset % 16 !== 0 || offset + 32 > bytes.length) continue;
        if (![4, 8].includes(bytes[offset + 14]) || ![2, 3].includes(bytes[offset + 15])) continue;
        let cursor = offset + 32;
        const readString = limit => {
            let length = 0, shift = 0, terminated = false;
            for (let i = 0; i < 9 && cursor < bytes.length; i++) {
                const byte = bytes[cursor++];
                length += (byte & 0x7f) * 2 ** shift;
                if (!Number.isSafeInteger(length) || length > limit) throw new Error('Oversized build info');
                if (!(byte & 0x80)) { terminated = true; break; }
                shift += 7;
            }
            if (!terminated || cursor + length > bytes.length) throw new Error('Truncated build info');
            const value = bytes.subarray(cursor, cursor + length);
            cursor += length;
            return value;
        };
        try {
            const version = decoder.decode(readString(128));
            const framed = readString(2 * 1024 * 1024);
            if (!/^go\d+\.\d+(?:\.\d+|(?:beta|rc)\d+)?$/.test(version)) continue;
            if (framed.length < 33 || !framed.subarray(0, 16).equals(moduleStart) || !framed.subarray(-16).equals(moduleEnd)) continue;
            const modules = decoder.decode(framed.subarray(16, -16));
            if (!modules.endsWith('\n') || modules.includes('\0') || !/^path\t[^\n]+\n/.test(modules)) continue;
            candidates.push({ version, modules });
        } catch { /* Unsupported/corrupt candidates never become a security pass. */ }
    }
    if (candidates.length !== 1) throw new Error('Missing, unsupported or ambiguous Go build info; metadata unverified');
    return candidates[0];
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
    try {
        if (process.argv.length !== 3) throw new Error('Usage: node go-build-info.mjs <verified-binary-copy>');
        const file = process.argv[2];
        if (statSync(file).size > 256 * 1024 * 1024) throw new Error('Executable exceeds fixture size limit');
        const info = parseGoBuildInfo(readFileSync(file));
        process.stdout.write(`go\t${info.version}\n${info.modules}`);
    } catch (error) {
        console.error(`[go-build-info] ${error.message}`);
        process.exitCode = 1;
    }
}
