// Checks that the engine's generated packs say Hash (--check). --brand first puts Hash's logo in place of the
// ones the prebuilt engine still has: the logo it was built with, Chromium's on its
// dark pages, and Chrome's mark in its icon set.
import fs from 'node:fs';
import path from 'node:path';
import z from 'node:zlib';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';

const root = process.argv[2], mode = process.argv[3];
assert(root && ['--check', '--brand'].includes(mode), 'Expected a resources directory and --check or --brand');
const file = name => path.join(root, name);
const logosByBytes = new Map(), logosByWidth = new Map();
for (const dir of ['chromium', 'default_100_percent/chromium', 'default_200_percent/chromium']) {
  const folder = 'engine/chromium/branding/theme/' + dir;
  for (const f of fs.readdirSync(folder).filter(f => f.endsWith('.png'))) {
    const bytes = fs.readFileSync(path.join(folder, f));
    logosByBytes.set(bytes.toString('base64'), bytes.readUInt32BE(16));
    logosByWidth.set(bytes.readUInt32BE(16), bytes);
  }
}
/// The logo the prebuilt engine was built with, by SHA-256, and its width.
const builtIn = new Map([
  ['06596d486ef50099cb25179f5ea01d6bd66ce2cbb64128955eff9fea201cbfe2', 16],
  ['b99a1d9a4ee33c4b9269a69b256984dd5e21bb01311354af747f710b9caa43c9', 24],
  ['f84c36a16202b601167e8dd4fffebe57403bcc8a3e9509c2300560c211f58fb3', 32],
  ['952e183a73fdbd6137d4f0c92593f9e2a4256f94cf873f59ddb5c11b687905b2', 48],
  ['cfa2e211fcbc1bb7afcfd8337fcddcc5cafdaebc07815a698d6850a96c105d9d', 64],
  ['0525574b19752cb0b87ef9cb5465ccf1bd7bcbd846445119b1f5f7ad8baf1a49', 128],
  ['272fd0cbb75106d26ef727c809e97002c4e2acc4eece923264cc12e2553969d1', 256],
]);
const builtInWidth = bytes => builtIn.get(crypto.createHash('sha256').update(bytes).digest('hex'));
const packs = ['resources.pak', 'chrome_100_percent.pak', 'chrome_200_percent.pak'];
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

/// Chrome's own mark in the icon set of the engine's pages, beside "About Hash" in its settings.
const chromeSymbol = /(<g id="chrome-product"(?: viewBox="([^"]*)")?>)\s*<path[\s\S]*?(<\/g>)/g;
function withHashSymbol(bytes) {
  if (bytes.length < 2 || bytes.readUInt16BE(0) !== 0x1f8b) return bytes;
  const text = z.gunzipSync(bytes).toString();
  const png = logosByWidth.get(48).toString('base64');
  const branded = text.replace(chromeSymbol, (_, open, box, close) => {
    const [x, y, width, height] = (box ?? '0 0 24 24').split(' ');
    return `${open}<image x="${x}" y="${y}" width="${width}" height="${height}" href="data:image/png;base64,${png}"></image>${close}`;
  });
  return branded === text ? bytes : z.gzipSync(branded, {level:9});
}

function repack(name, {header, entries}) {
  let at = header.length;
  entries.forEach((e, i) => { header.writeUInt32LE(at, 14 + i * 6); at += e.bytes.length; });
  header.writeUInt32LE(at, 14 + entries.length * 6);
  fs.writeFileSync(file(name), Buffer.concat([header, ...entries.map(e => e.bytes)]));
}

if (mode === '--brand') {
  for (const name of packs) {
    const pack = unpack(fs.readFileSync(file(name))), {entries} = pack;
    const dark = entries.filter(e => darkLogo(e.bytes));
    assert(dark.length <= 1, 'More than one dark logo');
    for (const e of dark) {
      const png = logosByWidth.get(128).toString('base64');
      e.bytes = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><image width="24" height="24" href="data:image/png;base64,${png}"/></svg>`);
    }
    for (const e of entries) {
      const width = builtInWidth(payload(e.bytes));
      e.bytes = width ? logosByWidth.get(width) : withHashSymbol(e.bytes);
    }
    repack(name, pack);
  }
  fs.writeFileSync(file('product_logo_32.png'), logosByWidth.get(32));
  // Notifications wear their helper's icon.
  const helpers = file('../Helpers');
  for (const app of fs.readdirSync(helpers).filter(f => f.endsWith('.app'))) {
    fs.copyFileSync('resources/Hash.icns', path.join(helpers, app, 'Contents/Resources/app.icns'));
  }
}

const brandIds = new Set();
for (const {ids, bytes} of unpack(fs.readFileSync(file('en.lproj/locale.pak'))).entries) {
  if (/\bHash\b/.test(payload(bytes).toString())) for (const id of ids) brandIds.add(id);
}
assert(brandIds.size > 500, 'Unexpected English product strings');
let logos = 0;
function checkPack(name) {
  for (const {bytes} of unpack(fs.readFileSync(file(name))).entries) {
    const raw = payload(bytes);
    assert(!darkLogo(bytes), "Chromium's logo is still on its dark pages");
    assert(!builtInWidth(raw), 'The old logo is still in ' + name);
    assert(raw.toString().search(chromeSymbol) < 0, "Chrome's mark is still in " + name);
    if (logosByBytes.has(raw.toString('base64'))) logos++;
  }
}
const locales = fs.readdirSync(root).filter(f => f.endsWith('.lproj'));
for (const name of packs) checkPack(name);
assert(logos >= 9, 'Unexpected product logo count ' + logos);
assert.equal(logosByBytes.get(fs.readFileSync(file('product_logo_32.png')).toString('base64')), 32);
const icon = fs.readFileSync('resources/Hash.icns');
const helpers = file('../Helpers');
for (const app of fs.readdirSync(helpers).filter(f => f.endsWith('.app'))) {
  assert(icon.equals(fs.readFileSync(path.join(helpers, app, 'Contents/Resources/app.icns'))), 'The old icon is still in ' + app);
}
console.log('Hash Chromium resources', {locales:locales.length, brandIds:brandIds.size, logos});
