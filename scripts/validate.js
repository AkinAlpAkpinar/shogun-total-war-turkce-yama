'use strict';

const fs = require('fs');
const path = require('path');
const { decodeBp8, decodeTga, parseMonoFont } = require('./patch_fonts.js');

function getGameDir(argv) {
  const idx = argv.indexOf('--game-dir');
  if (idx !== -1 && argv[idx + 1]) return path.resolve(argv[idx + 1]);
  if (argv[2] && !argv[2].startsWith('--')) return path.resolve(argv[2]);
  console.error('Kullanim: node scripts/validate.js --game-dir "<OyunKlasoru>"');
  process.exit(1);
}

function lexBuf(buf) {
  const entries = [];
  let i = 0;
  let lastKey = null;
  const n = buf.length;
  while (i < n) {
    if (buf[i] === 0x2f && buf[i + 1] === 0x2f) {
      while (i < n && buf[i] !== 0x0a) i++;
      if (i < n) i++;
      continue;
    }
    if (buf[i] === 0x5b && buf[i + 1] === 0x22) {
      let j = i + 2;
      while (j + 1 < n && !(buf[j] === 0x22 && buf[j + 1] === 0x5d)) j++;
      if (j + 1 < n) {
        lastKey = buf.subarray(i + 2, j).toString('latin1');
        i = j + 2;
        continue;
      }
    }
    if (buf[i] === 0x7b && buf[i + 1] === 0x22) {
      const start = i + 2;
      let j = start;
      while (j + 1 < n && !(buf[j] === 0x22 && buf[j + 1] === 0x7d)) j++;
      if (j + 1 < n) {
        entries.push({ key: lastKey || '', val: buf.subarray(start, j) });
        i = j + 2;
        continue;
      }
    }
    i++;
  }
  return entries;
}

function countSpecs(str) {
  const out = {};
  for (const sp of ['%s', '%d', '%C', '%G', '%k', '%%']) {
    let c = 0, p = 0;
    while ((p = str.indexOf(sp, p)) !== -1) { c++; p += sp.length; }
    out[sp] = c;
  }
  return out;
}

function main() {
  const gameDir = getGameDir(process.argv);
  const bkLoc = path.join(gameDir, 'TurkishMod_Backup', 'Loc', 'Eng');
  const loc = path.join(gameDir, 'Loc', 'Eng');
  const fonts = path.join(gameDir, 'MonoFont');
  const errors = [];

  if (!fs.existsSync(bkLoc)) {
    throw new Error(`Yedek klasoru bulunamadi: ${bkLoc}`);
  }

  // 1. Structural, format-specifier, encoding & integrity checks on Loc\Eng
  const locFiles = fs.readdirSync(bkLoc).sort();
  let totalChecked = 0;
  for (const fname of locFiles) {
    const bkPath = path.join(bkLoc, fname);
    if (!fs.statSync(bkPath).isFile()) continue;
    const bkBuf = fs.readFileSync(bkPath);
    const curBuf = fs.readFileSync(path.join(loc, fname));

    if (!fname.toLowerCase().endsWith('.txt')) {
      if (!bkBuf.equals(curBuf)) errors.push(`Metin disi dosya degismis: ${fname}`);
      continue;
    }

    const a = lexBuf(bkBuf);
    const b = lexBuf(curBuf);
    const isFixedSplitFile = fname === 'changes.txt' && b.length === a.length + 1;
    if (!isFixedSplitFile && a.length !== b.length) {
      errors.push(`${fname}: girdi sayisi uyusmuyor (${a.length} vs ${b.length})`);
      continue;
    }

    let offset = 0;
    for (let i = 0; i < a.length; i++) {
      totalChecked++;
      if (isFixedSplitFile && i === 1063) {
        if (a[i].key !== 'post_maintained_alliance_waffle' ||
            b[i].key !== 'post_maintained_alliance_waffle' ||
            b[i + 1].key !== 'post_maintained_alliance_waffle') {
          errors.push(`${fname}[${i}]: beklenmedik satir bolmesi (${a[i].key})`);
          break;
        }
        offset = 1;
        continue;
      }
      const bi = b[i + offset];
      if (a[i].key !== bi.key) {
        errors.push(`${fname}[${i}]: anahtar kaymasi '${a[i].key}' != '${bi.key}'`);
        break;
      }
      const sa = a[i].val.toString('latin1');
      const sb = bi.val.toString('latin1');
      const ca = countSpecs(sa);
      const cb = countSpecs(sb);
      for (const sp of Object.keys(ca)) {
        if (ca[sp] !== cb[sp]) {
          errors.push(`${fname}[${i}] (${a[i].key}): format ${sp} uyusmuyor (${ca[sp]} vs ${cb[sp]})`);
        }
      }
      const vb = bi.val;
      for (let k = 0; k < vb.length - 1; k++) {
        if ((vb[k] === 0xc3 || vb[k] === 0xc4 || vb[k] === 0xc5) && vb[k + 1] >= 0x80 && vb[k + 1] <= 0xbf) {
          errors.push(`${fname}[${i}] (${a[i].key}): olasi UTF-8 dizisi bulundu`);
          break;
        }
      }
      if (sb.includes('"}')) errors.push(`${fname}[${i}]: deger icinde "} bulundu`);
      if (a[i].key === 'LOC_LANGUAGE_SOUND' && sb !== 'loc\\eng\\') {
        errors.push(`LOC_LANGUAGE_SOUND bozulmus: ${sb}`);
      }
      if (a[i].key === 'null_txt_xzy' && sb !== 'null_txt') {
        errors.push(`null_txt_xzy bozulmus: ${sb}`);
      }
    }
  }
  console.log(`Metin dogrulama: ${totalChecked} girdi (${locFiles.length} dosya) kontrol edildi.`);

  // 2. Verify all 41 MonoFont .bp8 files
  const fontFiles = fs.readdirSync(fonts).filter(f => f.toLowerCase().endsWith('.bp8')).sort();
  const trBytes = [0xC7, 0xE7, 0xD0, 0xF0, 0xDD, 0xFD, 0xD6, 0xF6, 0xDE, 0xFE, 0xDC, 0xFC];
  let fontOk = 0;
  for (const ff of fontFiles) {
    const raw = fs.readFileSync(path.join(fonts, ff));
    const dec = decodeBp8(raw);
    const tga = decodeTga(dec.data);
    const pf = parseMonoFont(tga);
    if (pf.glyphs.length !== 224) {
      errors.push(`${ff}: glif sayisi ${pf.glyphs.length} != 224`);
      continue;
    }
    for (const tb of trBytes) {
      const g = pf.glyphs[tb - 0x20];
      let hasInk = false;
      for (let dy = 1; dy < pf.rowH; dy++) {
        for (let dx = 0; dx < g.width; dx++) {
          if (tga.pixels[((g.rowY + dy) * tga.w + g.x0 + dx) * 3] >= 16) { hasInk = true; break; }
        }
        if (hasInk) break;
      }
      if (!hasInk) errors.push(`${ff}: Turkce glif 0x${tb.toString(16)} bos!`);
    }
    fontOk++;
  }
  console.log(`Font dogrulama: ${fontOk}/${fontFiles.length} .bp8 fontu basariyla dogrulandi.`);

  if (errors.length > 0) {
    console.error(`\nDOGRULAMA HATASI (${errors.length} hata):`);
    for (const e of errors.slice(0, 30)) console.error('  - ' + e);
    process.exit(1);
  }
  console.log('\nTUM DOGRULAMALAR BASARILI!');
}

main();
