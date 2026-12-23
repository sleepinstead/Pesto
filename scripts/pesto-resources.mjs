// Checks that the engine's generated packs say Pesto (--check). --brand first puts Pesto's logo in place of the one Chromium
// draws on its own pages while they are dark, which the prebuilt engine still has.
import fs from 'node:fs';
import path from 'node:path';
import z from 'node:zlib';
import assert from 'node:assert/strict';

const root = process.argv[2], mode = process.argv[3];
assert(root && ['--check', '--brand'].includes(mode), 'Expected a resources directory and --check or --brand');
const file = name => path.join(root, name);
const logosByBytes = new Map();
for (const dir of ['chromium', 'default_100_percent/chromium', 'default_200_percent/chromium']) {
  const folder = 'engine/chromium/branding/theme/' + dir;
  for (const f of fs.readdirSync(folder).filter(f => f.endsWith('.png'))) {
    const bytes = fs.readFileSync(path.join(folder, f));
    logosByBytes.set(bytes.toString('base64'), bytes.readUInt32BE(16));
  }
}
function unpack(data) {
  const u16 = i => data.readUInt16LE(i), u32 = i => data.readUInt32LE(i);
  assert.equal(u32(0), 5);
  assert.equal(data[4], 1);
  const n = u16(8), aliasCount = u16(10);
  const end = 12 + (n + 1) * 6, start = end + aliasCount * 4;
  assert.equal(u32(14), start);
  assert.equal(u32(end - 4), data.length);
  const entries = [];
  for (let i = 12; i < end - 6; i += 6) {
    assert(u32(i+2) <= u32(i+8));
    entries.push({ids:[u16(i)], bytes:data.subarray(u32(i+2), u32(i+8))});
  }
  for (let i = end; i < start; i += 4) entries[u16(i+2)].ids.push(u16(i));
  return {header:Buffer.from(data.subarray(0,start)), entries};
}

function payload(bytes) {
  const magic = bytes.length >= 2 && bytes.readUInt16BE(0);
  if (magic === 0x1f8b) return z.gunzipSync(bytes);
  if (magic === 0x1e9b) {
    const body = z.brotliDecompressSync(bytes.subarray(8));
    assert.equal(body.length, bytes.readUIntLE(2,6));
    return body;
  }
  return bytes;
}

/// Chromium's logo for dark pages (chrome://resources/images/chrome_logo_dark.svg), known by its first curve.
const darkLogo = bytes => bytes.length < 1000 && payload(bytes).includes('M5.225 10.265A6.996');

if (mode === '--brand') {
  const {header, entries} = unpack(fs.readFileSync(file('resources.pak')));
  const found = entries.filter(e => darkLogo(e.bytes));
  assert(found.length <= 1, 'More than one dark logo');
  if (found.length) {
    const png = fs.readFileSync('engine/chromium/branding/theme/chromium/product_logo_128.png').toString('base64');
    found[0].bytes = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><image width="24" height="24" href="data:image/png;base64,${png}"/></svg>`);
    let at = header.length;
    entries.forEach((e, i) => { header.writeUInt32LE(at, 14 + i * 6); at += e.bytes.length; });
    header.writeUInt32LE(at, 14 + entries.length * 6);
    fs.writeFileSync(file('resources.pak'), Buffer.concat([header, ...entries.map(e => e.bytes)]));
  }
}

const brandIds = new Set();
for (const {ids, bytes} of unpack(fs.readFileSync(file('en.lproj/locale.pak'))).entries) {
  if (/\bPesto\b/.test(payload(bytes).toString())) for (const id of ids) brandIds.add(id);
}
assert(brandIds.size > 500, 'Unexpected English product strings');
let logos = 0;
function checkPack(name) {
  for (const {bytes} of unpack(fs.readFileSync(file(name))).entries) {
    const raw = payload(bytes);
    assert(!darkLogo(bytes), "Chromium's logo is still on its dark pages");
    if (logosByBytes.has(raw.toString('base64'))) logos++;
  }
}
const locales = fs.readdirSync(root).filter(f => f.endsWith('.lproj'));
for (const name of ['resources.pak', 'chrome_100_percent.pak', 'chrome_200_percent.pak']) checkPack(name);
assert(logos >= 9, 'Unexpected product logo count ' + logos);
assert.equal(logosByBytes.get(fs.readFileSync(file('product_logo_32.png')).toString('base64')), 32);
console.log('Pesto Chromium resources', {locales:locales.length, brandIds:brandIds.size, logos});
