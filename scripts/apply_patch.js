'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

// ---------------------------------------------------------------------------
// CLI argument parsing (--game-dir <path>)
// ---------------------------------------------------------------------------
function getGameDir(argv) {
  const idx = argv.indexOf('--game-dir');
  if (idx !== -1 && argv[idx + 1]) return path.resolve(argv[idx + 1]);
  if (argv[2] && !argv[2].startsWith('--')) return path.resolve(argv[2]);
  console.error('Kullanim: node scripts/apply_patch.js --game-dir "<OyunKlasoru>"');
  process.exit(1);
}

// ---------------------------------------------------------------------------
// Explicit Unicode -> Windows-1254 (Turkish ANSI) encoding table
// ---------------------------------------------------------------------------
const UNI_TO_WIN1254 = new Map([
  [0x00C7, 0xC7], [0x00E7, 0xE7], // Ç ç
  [0x011E, 0xD0], [0x011F, 0xF0], // Ğ ğ
  [0x0130, 0xDD], [0x0131, 0xFD], // İ ı
  [0x00D6, 0xD6], [0x00F6, 0xF6], // Ö ö
  [0x015E, 0xDE], [0x015F, 0xFE], // Ş ş
  [0x00DC, 0xDC], [0x00FC, 0xFC], // Ü ü
  [0x00C2, 0xC2], [0x00E2, 0xE2], // Â â
  [0x00CE, 0xCE], [0x00EE, 0xEE], // Î î
  [0x00DB, 0xDB], [0x00FB, 0xFB], // Û û
  [0x00C9, 0xC9], [0x00E9, 0xE9], // É é
  [0x00C8, 0xC8], [0x00E8, 0xE8], // È è
  [0x00C0, 0xC0], [0x00E0, 0xE0], // À à
  [0x00C1, 0xC1], [0x00E1, 0xE1], // Á á
  [0x00CD, 0xCD], [0x00ED, 0xED], // Í í
  [0x00D3, 0xD3], [0x00F3, 0xF3], // Ó ó
  [0x00DA, 0xDA], [0x00FA, 0xFA], // Ú ú
  [0x00C4, 0xC4], [0x00E4, 0xE4], // Ä ä
  [0x00DF, 0xDF], // ß
  [0x00D1, 0xD1], [0x00F1, 0xF1], // Ñ ñ
  [0x00CA, 0xCA], [0x00EA, 0xEA], // Ê ê
  [0x00CB, 0xCB], [0x00EB, 0xEB], // Ë ë
  [0x00CF, 0xCF], [0x00EF, 0xEF], // Ï ï
  [0x00D4, 0xD4], [0x00F4, 0xF4], // Ô ô
  [0x00B0, 0xB0], [0x00A9, 0xA9], [0x00AE, 0xAE],
  [0x2122, 0x99], [0x20AC, 0x80],
]);

function sanitizeText(s) {
  return s
    .replace(/[\u2018\u2019\u201A\u2032]/g, "'")
    .replace(/[\u201C\u201D\u201E\u2033]/g, "'")
    .replace(/[\u2013\u2014\u2212]/g, '-')
    .replace(/\u2026/g, '...')
    .replace(/\u00A0/g, ' ')
    .replace(/[\u200B-\u200D\uFEFF]/g, '')
    .replace(/\u0100/g, 'A').replace(/\u0101/g, 'a')
    .replace(/\u0112/g, 'E').replace(/\u0113/g, 'e')
    .replace(/\u012A/g, 'I').replace(/\u012B/g, 'i')
    .replace(/\u014C/g, 'O').replace(/\u014D/g, 'o')
    .replace(/\u016A/g, 'U').replace(/\u016B/g, 'u')
    .replace(/"/g, "'");
}

function encodeWin1254(str, ctx = '') {
  const clean = sanitizeText(str);
  if (clean.includes('"}')) {
    throw new Error(`Forbidden sequence "} in translation (${ctx})`);
  }
  const bytes = Buffer.allocUnsafe(clean.length);
  for (let i = 0; i < clean.length; i++) {
    const code = clean.charCodeAt(i);
    if (code < 0x80) bytes[i] = code;
    else if (UNI_TO_WIN1254.has(code)) bytes[i] = UNI_TO_WIN1254.get(code);
    else {
      throw new Error(`Unencodable character U+${code.toString(16).toUpperCase()} in ${ctx}`);
    }
  }
  return bytes;
}

function hash8(buf) {
  return crypto.createHash('sha256').update(buf).digest('hex').slice(0, 8);
}

// Byte-level lexer matching Shogun's localization format (no \" escaping)
function lexByteRanges(buf) {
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
        entries.push({ index: entries.length, key: lastKey || '', start, end: j });
        i = j + 2;
        continue;
      }
    }
    i++;
  }
  return entries;
}

function ensureBackup(gameDir) {
  const srcLoc = path.join(gameDir, 'Loc', 'Eng');
  const bkLoc = path.join(gameDir, 'TurkishMod_Backup', 'Loc', 'Eng');
  if (!fs.existsSync(srcLoc)) {
    throw new Error(`Loc\\Eng klasoru bulunamadi: ${srcLoc}`);
  }
  if (!fs.existsSync(path.join(bkLoc, 'Frontend.txt'))) {
    fs.mkdirSync(bkLoc, { recursive: true });
    for (const f of fs.readdirSync(srcLoc)) {
      const sp = path.join(srcLoc, f);
      if (fs.statSync(sp).isFile()) {
        fs.copyFileSync(sp, path.join(bkLoc, f));
      }
    }
    console.log(`Orijinal Loc\\Eng dosyalari yedeklendi -> ${bkLoc}`);
  } else {
    console.log(`Mevcut Loc\\Eng yedegi kullaniliyor -> ${bkLoc}`);
  }
  return bkLoc;
}

function main() {
  const gameDir = getGameDir(process.argv);
  const patchPath = path.resolve(__dirname, '..', 'translations', 'tr_patch.json');
  if (!fs.existsSync(patchPath)) {
    throw new Error(`Ceviri dosyasi bulunamadi: ${patchPath}`);
  }

  const bkLoc = ensureBackup(gameDir);
  const dstLoc = path.join(gameDir, 'Loc', 'Eng');
  const patchData = JSON.parse(fs.readFileSync(patchPath, 'utf8'));

  const allFiles = fs.readdirSync(bkLoc).sort();
  let filesPatched = 0;
  let totalReps = 0;
  let hashWarnings = 0;
  let skippedKeys = 0;

  for (const fname of allFiles) {
    const srcPath = path.join(bkLoc, fname);
    if (!fs.statSync(srcPath).isFile()) continue;
    const dstPath = path.join(dstLoc, fname);
    const srcBuf = fs.readFileSync(srcPath);

    const filePatch = patchData.files[fname];
    if (!filePatch) {
      fs.copyFileSync(srcPath, dstPath);
      continue;
    }

    const entries = lexByteRanges(srcBuf);
    const byIdx = new Map();
    for (const p of filePatch) byIdx.set(p.i, p);

    const parts = [];
    let cursor = 0;
    let fileReps = 0;

    for (const e of entries) {
      const rep = byIdx.get(e.index);
      if (!rep) continue;

      if (rep.k !== e.key) {
        console.warn(`  [UYARI] Anahtar uyusmadi: ${fname}[${e.index}] beklenen='${rep.k}' bulunan='${e.key}' (atlandi)`);
        skippedKeys++;
        continue;
      }

      const srcSlice = srcBuf.subarray(e.start, e.end);
      const srcHash = hash8(srcSlice);
      if (srcHash !== rep.h) {
        hashWarnings++;
      }

      let encoded;
      if (rep.split) {
        encoded = Buffer.concat([
          encodeWin1254(rep.t1, `${fname}[${e.index}]a`),
          Buffer.from('"}\r\n@{"', 'latin1'),
          encodeWin1254(rep.t2, `${fname}[${e.index}]b`),
        ]);
      } else {
        encoded = encodeWin1254(rep.t, `${fname}[${e.index}] key=${rep.k}`);
      }

      parts.push(srcBuf.subarray(cursor, e.start));
      parts.push(encoded);
      cursor = e.end;
      fileReps++;
      totalReps++;
    }

    parts.push(srcBuf.subarray(cursor));
    fs.writeFileSync(dstPath, Buffer.concat(parts));
    filesPatched++;
    console.log(`  YAMALANDI ${fname.padEnd(20)} ${String(fileReps).padStart(4)} girdi`);
  }

  // Ensure game uses Loc\Eng (lang.cfg = 0)
  const langCfgPath = path.join(gameDir, 'lang.cfg');
  fs.writeFileSync(langCfgPath, '0\r\n', 'ascii');

  console.log(`\nTamamlandi: ${filesPatched} dosya, ${totalReps} girdi Windows-1254 olarak yazildi.`);
  if (hashWarnings > 0) {
    console.warn(`[UYARI] ${hashWarnings} girdide kaynak surum farki (hash) tespit edildi; anahtar eslesmesiyle uygulandi.`);
  }
  if (skippedKeys > 0) {
    console.warn(`[UYARI] ${skippedKeys} girdi anahtar uyumsuzlugu nedeniyle atlandi.`);
  }
}

main();
