'use strict';

const fs = require('fs');
const path = require('path');

let SRC_DIR = '';
let DST_DIR = '';

function getGameDir(argv) {
  const idx = argv.indexOf('--game-dir');
  if (idx !== -1 && argv[idx + 1]) return path.resolve(argv[idx + 1]);
  if (argv[2] && !argv[2].startsWith('--')) return path.resolve(argv[2]);
  console.error('Kullanim: node scripts/patch_fonts.js --game-dir "<OyunKlasoru>"');
  process.exit(1);
}

function ensureBackup(gameDir) {
  const monoDir = path.join(gameDir, 'MonoFont');
  const bkDir = path.join(gameDir, 'TurkishMod_Backup', 'MonoFont');
  if (!fs.existsSync(monoDir)) {
    throw new Error(`MonoFont klasoru bulunamadi: ${monoDir}`);
  }
  const hasBackup = fs.existsSync(bkDir) &&
    fs.readdirSync(bkDir).some(f => f.toLowerCase().endsWith('.bp8'));
  if (!hasBackup) {
    fs.mkdirSync(bkDir, { recursive: true });
    for (const f of fs.readdirSync(monoDir)) {
      if (f.toLowerCase().endsWith('.bp8')) {
        fs.copyFileSync(path.join(monoDir, f), path.join(bkDir, f));
      }
    }
    console.log(`Orijinal MonoFont dosyalari yedeklendi -> ${bkDir}`);
  } else {
    console.log(`Mevcut MonoFont yedegi kullaniliyor -> ${bkDir}`);
  }
  return { monoDir, bkDir };
}

// ---------------------------------------------------------------------------
// 1. Exact .Bp8 decoder (mirrors ShogunM.exe 0x5a6130 + 0x6f522b)
// ---------------------------------------------------------------------------
function decodeBp8(buf) {
  let pos = 0;
  const out = [];
  let blocks = 0;
  while (pos < buf.length) {
    if (pos + 4 > buf.length) throw new Error('Truncated BP8 header');
    const w0 = (buf[pos] << 8) | buf[pos + 1];
    const w1 = (buf[pos + 2] << 8) | buf[pos + 3];
    pos += 4;
    const hasMore = (w0 & 0x8000) !== 0;
    const dictCount = (w0 & 0x7fff) + 1;
    const payloadCount = w1 + 1;
    const blockBytes = 4 + dictCount * 3 + payloadCount;
    if (blockBytes > 8192) {
      throw new Error(`BP8 block ${blocks} compressed size ${blockBytes} exceeds engine 8192 limit`);
    }
    if (pos + dictCount * 3 + payloadCount > buf.length) {
      throw new Error(`Truncated BP8 block ${blocks}`);
    }
    const tokens = buf.subarray(pos, pos + dictCount); pos += dictCount;
    const right = buf.subarray(pos, pos + dictCount); pos += dictCount;
    const left = buf.subarray(pos, pos + dictCount); pos += dictCount;
    const payload = buf.subarray(pos, pos + payloadCount); pos += payloadCount;

    // Build exact fast lookup table like FUN_006f530c
    const tbl = new Uint8Array(256);
    for (let i = dictCount - 1; i >= 0; i--) {
      const tok = tokens[i];
      const tag = i ^ 0x80;
      if (tag >= 128 && tbl[tok] === 0) {
        tbl[tok] = tag;
      } else {
        tbl[tok] = 0xff;
      }
    }

    const blockOut = [];
    const stack = [];
    for (let k = 0; k < payloadCount; k++) {
      stack.push(payload[k], dictCount - 1);
      while (stack.length > 0) {
        let maxIdx = stack.pop();
        let ch = stack.pop();
        while (true) {
          const t = tbl[ch];
          if (t === 0) {
            blockOut.push(ch);
            break;
          }
          let idx;
          if (t === 0xff) {
            idx = maxIdx;
            while (idx >= 0 && tokens[idx] !== ch) idx--;
            if (idx < 0) {
              blockOut.push(ch);
              break;
            }
          } else {
            idx = t - 0x80;
            if (idx > maxIdx) {
              blockOut.push(ch);
              break;
            }
          }
          // Push right first (so left expands first)
          stack.push(right[idx], idx - 1);
          ch = left[idx];
          maxIdx = idx - 1;
          if (maxIdx < 0) {
            blockOut.push(ch);
            break;
          }
        }
      }
    }

    if (blockOut.length > 8192) {
      throw new Error(`BP8 block ${blocks} decompressed size ${blockOut.length} exceeds engine 8192 limit`);
    }
    for (let i = 0; i < blockOut.length; i++) out.push(blockOut[i]);
    blocks++;
    if (!hasMore) break;
  }
  return { data: Buffer.from(out), blocks, consumed: pos };
}

// ---------------------------------------------------------------------------
// 2. Exact .Bp8 encoder (BPE with safe <= 8192 compressed & decompressed limits)
// ---------------------------------------------------------------------------
function encodeBp8Chunk(chunk, isLast) {
  // Check unused bytes
  const used = new Uint8Array(256);
  for (let i = 0; i < chunk.length; i++) used[chunk[i]] = 1;
  const free = [];
  for (let b = 0; b < 256; b++) {
    if (!used[b]) free.push(b);
  }
  if (free.length === 0) {
    // Recursively split chunk if all 256 byte values appear
    const mid = chunk.length >> 1;
    const b1 = encodeBp8Chunk(chunk.subarray(0, mid), false);
    const b2 = encodeBp8Chunk(chunk.subarray(mid), isLast);
    return Buffer.concat([b1, b2]);
  }

  // Greedy BPE compression using unused bytes (fast, capped at 128 dict entries)
  let data = Array.from(chunk);
  const tokens = [];
  const left = [];
  const right = [];
  const maxDict = Math.min(free.length, 128);

  for (let iter = 0; iter < maxDict; iter++) {
    if (data.length < 16) break;
    // Count bigrams using flat Int32Array(65536)
    const counts = new Int32Array(65536);
    let bestPair = -1;
    let bestCount = 3; // need at least 4 occurrences to beat 3 dict bytes overhead
    for (let i = 0; i < data.length - 1; i++) {
      const pair = (data[i] << 8) | data[i + 1];
      const c = ++counts[pair];
      if (c > bestCount) {
        bestCount = c;
        bestPair = pair;
      }
    }
    if (bestPair === -1) break;
    const a = (bestPair >> 8) & 0xff;
    const b = bestPair & 0xff;
    const tok = free[iter];

    const next = [];
    for (let i = 0; i < data.length; i++) {
      if (i < data.length - 1 && data[i] === a && data[i + 1] === b) {
        next.push(tok);
        i++;
      } else {
        next.push(data[i]);
      }
    }
    // Verify net gain (each dict entry costs 3 bytes)
    if (data.length - next.length <= 3) break;
    data = next;
    tokens.push(tok);
    left.push(a);
    right.push(b);
  }

  // Engine requires dictCount >= 1
  if (tokens.length === 0) {
    tokens.push(free[0]);
    left.push(0);
    right.push(0);
  }

  const dictCount = tokens.length;
  const payloadCount = data.length;
  const totalSize = 4 + dictCount * 3 + payloadCount;
  if (totalSize > 8192) {
    // Safety split
    const mid = chunk.length >> 1;
    const b1 = encodeBp8Chunk(chunk.subarray(0, mid), false);
    const b2 = encodeBp8Chunk(chunk.subarray(mid), isLast);
    return Buffer.concat([b1, b2]);
  }

  const out = Buffer.allocUnsafe(totalSize);
  const w0 = (isLast ? 0 : 0x8000) | (dictCount - 1);
  const w1 = payloadCount - 1;
  out[0] = (w0 >> 8) & 0xff;
  out[1] = w0 & 0xff;
  out[2] = (w1 >> 8) & 0xff;
  out[3] = w1 & 0xff;
  let p = 4;
  for (let i = 0; i < dictCount; i++) out[p++] = tokens[i];
  for (let i = 0; i < dictCount; i++) out[p++] = right[i];
  for (let i = 0; i < dictCount; i++) out[p++] = left[i];
  for (let i = 0; i < payloadCount; i++) out[p++] = data[i];
  return out;
}

function encodeBp8(tgaBuf) {
  const MAX_CHUNK = 4096;
  const parts = [];
  for (let off = 0; off < tgaBuf.length; off += MAX_CHUNK) {
    const end = Math.min(off + MAX_CHUNK, tgaBuf.length);
    const isLast = end >= tgaBuf.length;
    parts.push(encodeBp8Chunk(tgaBuf.subarray(off, end), isLast));
  }
  return Buffer.concat(parts);
}

// ---------------------------------------------------------------------------
// 3. TGA (type 2 & 10, 24-bit) decoder & encoder
// ---------------------------------------------------------------------------
function decodeTga(buf) {
  const idLen = buf[0];
  const imgType = buf[2];
  const w = buf.readUInt16LE(12);
  const h = buf.readUInt16LE(14);
  const bpp = buf[16];
  const desc = buf[17];
  const bytesPerPx = bpp >> 3;
  const pixels = Buffer.alloc(w * h * 3);
  let src = 18 + idLen;

  if (imgType === 10) {
    let px = 0;
    const total = w * h;
    while (px < total) {
      const hdr = buf[src++];
      const count = (hdr & 0x7f) + 1;
      if (hdr & 0x80) {
        const b = buf[src], g = buf[src + 1], r = buf[src + 2];
        src += bytesPerPx;
        for (let i = 0; i < count; i++, px++) {
          pixels[px * 3] = b; pixels[px * 3 + 1] = g; pixels[px * 3 + 2] = r;
        }
      } else {
        for (let i = 0; i < count; i++, px++) {
          pixels[px * 3] = buf[src]; pixels[px * 3 + 1] = buf[src + 1]; pixels[px * 3 + 2] = buf[src + 2];
          src += bytesPerPx;
        }
      }
    }
  } else if (imgType === 2) {
    for (let px = 0; px < w * h; px++) {
      pixels[px * 3] = buf[src]; pixels[px * 3 + 1] = buf[src + 1]; pixels[px * 3 + 2] = buf[src + 2];
      src += bytesPerPx;
    }
  } else {
    throw new Error(`Unsupported TGA imgType ${imgType}`);
  }

  if ((desc & 0x20) === 0) {
    const rb = w * 3;
    const tmp = Buffer.alloc(rb);
    for (let y = 0; y < (h >> 1); y++) {
      const top = y * rb, bot = (h - 1 - y) * rb;
      pixels.copy(tmp, 0, top, top + rb);
      pixels.copy(pixels, top, bot, bot + rb);
      tmp.copy(pixels, bot);
    }
  }
  return { w, h, pixels };
}

function encodeTgaRle24(w, h, pixels) {
  const hdr = Buffer.alloc(18);
  hdr[2] = 10; // RLE truecolor
  hdr.writeUInt16LE(w, 12);
  hdr.writeUInt16LE(h, 14);
  hdr[16] = 24;
  hdr[17] = 0x20; // top-left origin

  const out = [hdr];
  const eq = (p1, p2) =>
    pixels[p1] === pixels[p2] &&
    pixels[p1 + 1] === pixels[p2 + 1] &&
    pixels[p1 + 2] === pixels[p2 + 2];

  for (let y = 0; y < h; y++) {
    const rowStart = y * w * 3;
    let x = 0;
    const rowBuf = [];
    while (x < w) {
      const p = rowStart + x * 3;
      // Measure run length
      let run = 1;
      while (x + run < w && run < 128 && eq(p, rowStart + (x + run) * 3)) {
        run++;
      }
      if (run >= 2) {
        rowBuf.push(0x80 | (run - 1), pixels[p], pixels[p + 1], pixels[p + 2]);
        x += run;
      } else {
        // Raw packet until a run of >= 2 starts or max 128 pixels
        const startX = x;
        let len = 1;
        x++;
        while (x < w && len < 128) {
          const cur = rowStart + x * 3;
          if (x + 1 < w && eq(cur, cur + 3)) break;
          len++;
          x++;
        }
        rowBuf.push(len - 1);
        for (let i = 0; i < len; i++) {
          const q = rowStart + (startX + i) * 3;
          rowBuf.push(pixels[q], pixels[q + 1], pixels[q + 2]);
        }
      }
    }
    out.push(Buffer.from(rowBuf));
  }
  return Buffer.concat(out);
}

// ---------------------------------------------------------------------------
// 4. MonoFont parser (mirrors ShogunM.exe 0x5b6604 + 0x5b67f4)
// ---------------------------------------------------------------------------
function parseMonoFont(tga) {
  const { w, h, pixels } = tga;
  const isPx = (x, y, b, g, r) => {
    const i = (y * w + x) * 3;
    return pixels[i] === b && pixels[i + 1] === g && pixels[i + 2] === r;
  };
  let rowH = 0;
  for (let y = 1; y < h; y++) {
    if (isPx(0, y, 255, 255, 255) || isPx(0, y, 255, 0, 0)) {
      rowH = y;
      break;
    }
  }
  if (rowH === 0) throw new Error('Could not detect rowH');

  const glyphs = [];
  let inGlyph = false;
  let curStart = 0;
  let y = 0;
  let x = 0;
  while (glyphs.length < 224 && y < h) {
    while (x < w) {
      if (isPx(x, y, 255, 255, 255)) {
        inGlyph = !inGlyph;
        if (!inGlyph) {
          glyphs.push({
            code: 0x20 + glyphs.length,
            rowY: y,
            x0: curStart,
            x1: x,
            width: x - curStart + 1,
          });
          break;
        } else {
          curStart = x;
        }
      }
      x++;
    }
    x++;
    if (x >= w) {
      if (inGlyph) {
        glyphs.push({
          code: 0x20 + glyphs.length,
          rowY: y,
          x0: curStart,
          x1: curStart,
          width: 1,
        });
      }
      y += rowH;
      x = 0;
    }
  }
  return { rowH, glyphs };
}

// ---------------------------------------------------------------------------
// 5. Pixel grid helpers for glyph synthesis
// ---------------------------------------------------------------------------
function readGlyph(tga, rowH, g) {
  const grid = Array.from({ length: rowH }, () => new Uint8Array(g.width));
  for (let dy = 1; dy < rowH; dy++) {
    for (let dx = 0; dx < g.width; dx++) {
      const i = ((g.rowY + dy) * tga.w + g.x0 + dx) * 3;
      grid[dy][dx] = tga.pixels[i]; // grayscale blue channel (R=G=B)
    }
  }
  return grid;
}

function getBounds(grid, threshold = 8) {
  const H = grid.length;
  const W = grid[0].length;
  let minY = H, maxY = -1, minX = W, maxX = -1;
  for (let y = 1; y < H; y++) {
    for (let x = 0; x < W; x++) {
      if (grid[y][x] >= threshold) {
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
      }
    }
  }
  if (maxY < 0) return null;
  return { minY, maxY, minX, maxX, cx: (minX + maxX) / 2, w: maxX - minX + 1, h: maxY - minY + 1 };
}

function cloneGrid(grid) {
  return grid.map(r => Uint8Array.from(r));
}

function newGrid(rowH, width) {
  return Array.from({ length: rowH }, () => new Uint8Array(width));
}

function maxVal(grid, y0 = 1, y1 = grid.length - 1) {
  let m = 0;
  for (let y = Math.max(1, y0); y <= Math.min(grid.length - 1, y1); y++) {
    for (let x = 0; x < grid[y].length; x++) {
      if (grid[y][x] > m) m = grid[y][x];
    }
  }
  return m || 255;
}

// Compute horizontal center of mass of a subset of rows
function xCenterOfMass(grid, y0, y1) {
  let sumX = 0, sumW = 0;
  for (let y = Math.max(1, y0); y <= Math.min(grid.length - 1, y1); y++) {
    for (let x = 0; x < grid[y].length; x++) {
      const v = grid[y][x];
      if (v > 0) {
        sumX += x * v;
        sumW += v;
      }
    }
  }
  return sumW > 0 ? sumX / sumW : (grid[0].length - 1) / 2;
}

// Shift a glyph grid upward by `shift` rows if needed (never touching row 0)
function ensureTopRoom(grid, needRows, threshold = 8) {
  const b = getBounds(grid, threshold);
  if (!b) return grid;
  if (b.minY >= 1 + needRows) return grid;
  return grid; // don't break baseline! Instead compress accent into y=1..b.minY-1
}

// Extract a single dot from a diaeresis glyph (e.g., Ï or Ö) by taking the left or right dot
function extractDotBand(accentGrid, baseGrid) {
  const ab = getBounds(accentGrid, 16);
  const bb = getBounds(baseGrid, 16);
  if (!ab || !bb) return null;
  if (ab.minY >= bb.minY) return null;

  // Find accent rows above base top (or down to a gap)
  let dotTop = ab.minY;
  let dotBot = Math.min(ab.maxY, bb.minY - 1);
  // Trim trailing zero rows
  while (dotBot > dotTop) {
    let any = false;
    for (let x = 0; x < accentGrid[0].length; x++) {
      if (accentGrid[dotBot][x] >= 16) { any = true; break; }
    }
    if (any) break;
    dotBot--;
  }
  // If there is a clear blank row gap inside accentGrid between dotTop and bb.minY+1, tighten
  return { dotTop, dotBot, baseTop: bb.minY };
}

// Check if a lowercase `i` already has a detached dot (like machado*)
function detectDotGap(iGrid) {
  const b = getBounds(iGrid, 16);
  if (!b) return null;
  const rowHasInk = [];
  for (let y = b.minY; y <= b.maxY; y++) {
    let maxR = 0;
    for (let x = 0; x < iGrid[0].length; x++) if (iGrid[y][x] > maxR) maxR = iGrid[y][x];
    rowHasInk.push({ y, maxR });
  }
  // Look for a clear low-density gap in the top half of the glyph
  const midY = b.minY + Math.floor((b.maxY - b.minY) * 0.48);
  for (let idx = 1; idx < rowHasInk.length - 1; idx++) {
    const r = rowHasInk[idx];
    if (r.y <= midY && r.maxR < 24) {
      // Confirm ink above and below
      const aboveInk = rowHasInk.slice(0, idx).some(q => q.maxR >= 64);
      const belowInk = rowHasInk.slice(idx + 1).some(q => q.maxR >= 64);
      if (aboveInk && belowInk) {
        return { gapY: r.y, dotTop: b.minY, dotBot: r.y - 1 };
      }
    }
  }
  return null;
}

// Also detect a semi-connected dot on small-caps/tiny fonts (not used unless truly clear)
// Draw an anti-aliased crisp dot centered at (cx, cy) with radii (rx, ry) and peak brightness
function drawDot(grid, cx, cy, rx, ry, peak = 255) {
  const H = grid.length;
  const W = grid[0].length;
  const y0 = Math.max(1, Math.floor(cy - ry - 1));
  const y1 = Math.min(H - 1, Math.ceil(cy + ry + 1));
  const x0 = Math.max(0, Math.floor(cx - rx - 1));
  const x1 = Math.min(W - 1, Math.ceil(cx + rx + 1));
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      // 4x4 supersampling for smooth anti-aliasing matching TGA font rasterization
      let hit = 0;
      for (let sy = 0; sy < 4; sy++) {
        for (let sx = 0; sx < 4; sx++) {
          const px = x + (sx + 0.5) / 4 - 0.5;
          const py = y + (sy + 0.5) / 4 - 0.5;
          const nx = (px - cx) / rx;
          const ny = (py - cy) / ry;
          if (nx * nx + ny * ny <= 1.0) hit++;
        }
      }
      if (hit > 0) {
        const val = Math.round((hit / 16) * peak);
        if (val > grid[y][x]) grid[y][x] = val;
      }
    }
  }
}

// Draw an anti-aliased crisp U-shaped breve arc (˘) centered at cx, spanning yTop..yBot
function drawBreve(grid, cx, yTop, yBot, halfWidth, stroke, peak = 255) {
  const H = grid.length;
  const W = grid[0].length;
  const minY = Math.max(1, Math.floor(yTop - stroke - 1));
  const maxY = Math.min(H - 1, Math.ceil(yBot + stroke + 1));
  const minX = Math.max(0, Math.floor(cx - halfWidth - stroke - 1));
  const maxX = Math.min(W - 1, Math.ceil(cx + halfWidth + stroke + 1));

  // Parabolic cup: y(u) = yBot - (yBot - yTop) * u^2 for u in [-1, 1]
  // Noticeable U-dip so breve is unmistakably distinct from macron even at small sizes
  const depth = Math.max(1.35, yBot - yTop);
  const samples = 48;
  const pts = [];
  for (let i = 0; i <= samples; i++) {
    const u = -1 + (2 * i) / samples;
    const x = cx + u * halfWidth;
    const y = yBot - depth * Math.pow(Math.abs(u), 2.0);
    // Slightly thicker at center bottom (1.18x), tapered at horns (0.70x)
    const r = stroke * (1.18 - 0.48 * u * u);
    pts.push({ x, y, r });
  }

  for (let y = minY; y <= maxY; y++) {
    for (let x = minX; x <= maxX; x++) {
      let hit = 0;
      for (let sy = 0; sy < 4; sy++) {
        for (let sx = 0; sx < 4; sx++) {
          const px = x + (sx + 0.5) / 4 - 0.5;
          const py = y + (sy + 0.5) / 4 - 0.5;
          let inside = false;
          for (let i = 0; i < pts.length; i++) {
            const dx = px - pts[i].x;
            const dy = py - pts[i].y;
            if (dx * dx + dy * dy <= pts[i].r * pts[i].r) {
              inside = true;
              break;
            }
          }
          if (inside) hit++;
        }
      }
      if (hit > 0) {
        const val = Math.round((hit / 16) * peak);
        if (val > grid[y][x]) grid[y][x] = val;
      }
    }
  }
}

// Compute horizontal bounds after possibly widening a grid to fit centered accents
function compositeCedilla(baseGrid, cedSrcGrid, plainRefGrid) {
  const baseB = getBounds(baseGrid, 16);
  const refB = getBounds(plainRefGrid, 16);
  const cedB = getBounds(cedSrcGrid, 16);
  const rowH = baseGrid.length;
  const out = cloneGrid(baseGrid);
  if (!baseB || !refB || !cedB) return out;

  // Start extracting cedilla 1 row above bottom of plain C/c so it joins seamlessly
  const cutY = Math.max(1, refB.maxY - 1);
  if (cedB.maxY <= refB.maxY) return out;

  // Center of base letter's bottom curve (use bottom 35% of base letter)
  const botStart = baseB.minY + Math.floor((baseB.maxY - baseB.minY) * 0.65);
  const baseBotCx = xCenterOfMass(baseGrid, botStart, baseB.maxY);

  // Center of cedilla stem in the first 2 rows below plain C/c
  const joinY0 = refB.maxY;
  const joinY1 = Math.min(cedB.maxY, refB.maxY + 2);
  const cedCx = xCenterOfMass(cedSrcGrid, joinY0, joinY1);

  const shiftX = Math.round(baseBotCx - cedCx);
  // Vertically align refB.maxY -> baseB.maxY (exact baseline match!)
  const shiftY = baseB.maxY - refB.maxY;

  for (let y = cutY; y <= cedB.maxY; y++) {
    const dy = y + shiftY;
    if (dy < 1 || dy >= rowH) continue;
    for (let x = 0; x < cedSrcGrid[0].length; x++) {
      const v = cedSrcGrid[y][x];
      if (v === 0) continue;
      // Avoid grabbing the top side curve of C that hangs out to the left/right at cutY
      if (y < refB.maxY && plainRefGrid[y] && x < plainRefGrid[y].length && plainRefGrid[y][x] >= 32) {
        // Skip only if it's purely part of C far from cedilla center
        if (Math.abs(x - cedCx) > Math.max(2, baseB.w * 0.25)) continue;
      }
      const dx = x + shiftX;
      if (dx >= 0 && dx < out[0].length) {
        if (v > out[dy][dx]) out[dy][dx] = v;
      }
    }
  }
  return out;
}

// Clear a glyph slot and write new pixels + exact 2 white marker pixels
function writeGlyph(tga, pf, code, grid) {
  const idx = code - 0x20;
  const g = pf.glyphs[idx];
  const next = idx + 1 < pf.glyphs.length ? pf.glyphs[idx + 1] : null;
  const cellX0 = g.x0;
  const maxX = (next && next.rowY === g.rowY) ? (next.x0 - 2) : (tga.w - 2);
  const newW = grid[0].length;
  if (cellX0 + newW - 1 > maxX) {
    throw new Error(`Glyph 0x${code.toString(16)} width ${newW} exceeds available ${maxX - cellX0 + 1} (cellX0=${cellX0}, maxX=${maxX})`);
  }

  // Clear old white marker row inside old glyph + new glyph width
  const clearEndX = Math.max(g.x1, cellX0 + newW - 1);
  for (let x = cellX0; x <= Math.min(clearEndX, maxX); x++) {
    const i = (g.rowY * tga.w + x) * 3;
    tga.pixels[i] = 0; tga.pixels[i + 1] = 0; tga.pixels[i + 2] = 0;
  }

  // Clear old pixel body across entire available cell width
  for (let dy = 1; dy < pf.rowH; dy++) {
    const y = g.rowY + dy;
    if (y >= tga.h) break;
    for (let x = cellX0; x <= maxX; x++) {
      const i = (y * tga.w + x) * 3;
      tga.pixels[i] = 0; tga.pixels[i + 1] = 0; tga.pixels[i + 2] = 0;
    }
  }

  // Write new glyph pixels
  for (let dy = 1; dy < pf.rowH; dy++) {
    const y = g.rowY + dy;
    if (y >= tga.h) break;
    for (let dx = 0; dx < newW; dx++) {
      const v = grid[dy][dx];
      const i = (y * tga.w + cellX0 + dx) * 3;
      tga.pixels[i] = v; tga.pixels[i + 1] = v; tga.pixels[i + 2] = v;
    }
  }

  // Write exact two white marker pixels on rowY
  const m0 = (g.rowY * tga.w + cellX0) * 3;
  const m1 = (g.rowY * tga.w + cellX0 + newW - 1) * 3;
  tga.pixels[m0] = 255; tga.pixels[m0 + 1] = 255; tga.pixels[m0 + 2] = 255;
  tga.pixels[m1] = 255; tga.pixels[m1 + 1] = 255; tga.pixels[m1 + 2] = 255;

  // Update in-memory record
  g.x1 = cellX0 + newW - 1;
  g.width = newW;
}

// Pad a glyph horizontally if we need room to center a dot or breve over narrow letters (like I/i)
function padGlyph(grid, minWidth) {
  const curW = grid[0].length;
  if (curW >= minWidth) return { grid: cloneGrid(grid), padLeft: 0 };
  const totalPad = minWidth - curW;
  const padLeft = Math.floor(totalPad / 2);
  const out = newGrid(grid.length, minWidth);
  for (let y = 1; y < grid.length; y++) {
    out[y].set(grid[y], padLeft);
  }
  return { grid: out, padLeft };
}

function getAvailableWidth(tga, pf, code) {
  const idx = code - 0x20;
  const g = pf.glyphs[idx];
  const next = idx + 1 < pf.glyphs.length ? pf.glyphs[idx + 1] : null;
  const maxX = (next && next.rowY === g.rowY) ? (next.x0 - 2) : (tga.w - 2);
  return maxX - g.x0 + 1;
}

// ---------------------------------------------------------------------------
// 6. Patch a single font file
// ---------------------------------------------------------------------------
function patchFontFile(fname) {
  const raw = fs.readFileSync(path.join(SRC_DIR, fname));
  const dec = decodeBp8(raw);
  const tga = decodeTga(dec.data);
  const pf = parseMonoFont(tga);
  if (pf.glyphs.length !== 224) {
    throw new Error(`${fname}: expected 224 glyphs, got ${pf.glyphs.length}`);
  }

  const G = code => readGlyph(tga, pf.rowH, pf.glyphs[code - 0x20]);

  const gC = G(0x43), gc = G(0x63);
  const gCced = G(0xC7), gcced = G(0xE7);
  const gG = G(0x47), gg = G(0x67);
  const gI = G(0x49), gi = G(0x69);
  const gIdia = G(0xCF), gidia = G(0xEF);
  const gO = G(0x4F), go = G(0x6F);
  const gOdia = G(0xD6), godia = G(0xF6);
  const gS = G(0x53), gs = G(0x73);

  const bG = getBounds(gG, 16);
  const bg = getBounds(gg, 16);
  const bI = getBounds(gI, 16);
  const bi = getBounds(gi, 16);
  const bO = getBounds(gO, 16);
  const bo = getBounds(go, 16);

  const peakUpper = maxVal(gOdia, 1, bO ? bO.minY : 4);
  const peakLower = maxVal(godia, 1, bo ? bo.minY : 4);
  const upperBand = extractDotBand(gOdia, gO) || extractDotBand(gIdia, gI);
  const lowerBand = extractDotBand(godia, go) || extractDotBand(gidia, gi);

  // Measure dot thickness from diaeresis / font size
  const upperH = bO ? bO.h : 12;
  const lowerH = bo ? bo.h : 10;

  // --- 1. Ş (0xDE) & ş (0xFE) ---
  const gSced = compositeCedilla(gS, gCced, gC);
  const gsced = compositeCedilla(gs, gcced, gc);
  writeGlyph(tga, pf, 0xDE, gSced);
  writeGlyph(tga, pf, 0xFE, gsced);

  // --- 2. İ (0xDD) ---
  {
    const avail = getAvailableWidth(tga, pf, 0xDD);
    const dotTop = upperBand ? upperBand.dotTop : Math.max(1, bI.minY - 3);
    const dotBot = upperBand ? upperBand.dotBot : Math.max(1, bI.minY - 1);
    const bandH = Math.max(1, dotBot - dotTop + 1);
    // Keep crisp gap of >= 1px above stem when room permits
    const maxBot = Math.max(1, bI.minY - (bI.minY >= 4 ? 1.35 : 0.9));
    let cy = (dotTop + dotBot) / 2;
    let ry = Math.max(0.58, Math.min(bandH * 0.52, upperH * 0.11));
    let rx = Math.max(0.62, Math.min(ry * 1.12, upperH * 0.12));
    if (cy + ry > maxBot) {
      cy = Math.max(1 + ry * 0.65, maxBot - ry * 0.7);
    }
    if (cy - ry < 0.75) {
      cy = Math.max(1.0, (1 + Math.max(1, bI.minY - 1)) / 2);
      ry = Math.max(0.55, Math.min(ry, Math.max(0.55, cy - 0.7)));
      rx = Math.max(0.62, rx);
    }
    const needW = Math.min(avail, Math.max(gI[0].length, Math.ceil(rx * 2 + 2)));
    const { grid: gIdot } = padGlyph(gI, needW);
    const stemCx = xCenterOfMass(gIdot, bI.minY + 1, bI.maxY - 1);
    drawDot(gIdot, stemCx, cy, rx, ry, Math.max(230, peakUpper));
    writeGlyph(tga, pf, 0xDD, gIdot);
  }

  // --- 3. ı (0xFD) & i (0x69) ---
  const gr = G(0x72); // 'r' gives exact x-height stem top for mixed-case fonts
  const br = getBounds(gr, 48);
  const gn = G(0x6E);
  const bn = getBounds(gn, 48);
  const isMixedCaseDottedI = fname.toLowerCase().startsWith('machado') ||
    Boolean(detectDotGap(gi)) ||
    (br && bi && bi.minY + 1 < br.minY && bn && bi.minY + 1 < bn.minY);
  let iMode;
  if (isMixedCaseDottedI) {
    // Mixed-case font (machado*): leave i (0x69) untouched, erase dot rows above x-height top for ı (0xFD)
    iMode = 'erased-dot';
    const xHeightTop = br ? br.minY : (bn ? bn.minY : bi.minY + 2);
    const gidotless = cloneGrid(gi);
    for (let y = 1; y < xHeightTop; y++) {
      gidotless[y].fill(0);
    }
    writeGlyph(tga, pf, 0xFD, gidotless);
  } else {
    // Small-caps font (copper*, copperb*, marchant*):
    // Copy dotless i -> ı (0xFD), and add a crisp single dot to i (0x69)!
    iMode = 'added-dot-to-i';
    writeGlyph(tga, pf, 0xFD, cloneGrid(gi));

    const availI = getAvailableWidth(tga, pf, 0x69);
    const dotTop = lowerBand ? lowerBand.dotTop : Math.max(1, bi.minY - 3);
    const dotBot = lowerBand ? lowerBand.dotBot : Math.max(1, bi.minY - 1);
    const bandH = Math.max(1, dotBot - dotTop + 1);
    const maxBot = Math.max(1, bi.minY - (bi.minY >= 4 ? 1.25 : 0.85));
    let cy = (dotTop + dotBot) / 2;
    let ry = Math.max(0.55, Math.min(bandH * 0.5, lowerH * 0.12));
    let rx = Math.max(0.58, Math.min(ry * 1.12, lowerH * 0.13));
    if (cy + ry > maxBot) {
      cy = Math.max(1 + ry * 0.65, maxBot - ry * 0.7);
    }
    if (cy - ry < 0.75) {
      cy = Math.max(1.0, (1 + Math.max(1, bi.minY - 1)) / 2);
      ry = Math.max(0.55, Math.min(ry, Math.max(0.55, cy - 0.7)));
      rx = Math.max(0.58, rx);
    }
    const needW = Math.min(availI, Math.max(gi[0].length, Math.ceil(rx * 2 + 2)));
    const { grid: giDotted } = padGlyph(gi, needW);
    const stemCx = xCenterOfMass(giDotted, bi.minY + 1, bi.maxY - 1);
    drawDot(giDotted, stemCx, cy, rx, ry, Math.max(230, peakLower));
    writeGlyph(tga, pf, 0x69, giDotted);
  }

  // --- 4. Ğ (0xD0) ---
  const isBold = fname.toLowerCase().startsWith('copperb');
  const strokeBoost = isBold ? 1.28 : 1.0;
  {
    const gGbreve = cloneGrid(gG);
    const bandTop = upperBand ? upperBand.dotTop : Math.max(1, bG.minY - 3);
    const bandBot = Math.max(bandTop, bG.minY - (bG.minY >= 5 ? 1.4 : 1.05));
    let yTop = Math.max(1.0, bandTop);
    let yBot = Math.max(yTop + 1.2, bandBot);
    if (bG.minY <= 2) {
      yTop = 1.0;
      yBot = 1.35;
    } else if (yBot - yTop < Math.min(2.1, bG.minY - 1.5)) {
      yTop = Math.max(1.0, yBot - Math.max(1.7, upperH * 0.17));
    }
    const stroke = Math.max(0.52, Math.min(1.55, upperH * 0.058 * strokeBoost));
    const halfW = Math.max(1.35, Math.min(bG.w * 0.28, (yBot - yTop) * 1.35 + stroke * 1.15));
    const gCx = (bG.minX + bG.maxX) / 2;
    drawBreve(gGbreve, gCx, yTop, yBot, halfW, stroke, Math.max(235, peakUpper));
    writeGlyph(tga, pf, 0xD0, gGbreve);
  }

  // --- 5. ğ (0xF0) ---
  {
    const ggbreve = cloneGrid(gg);
    const bandTop = lowerBand ? lowerBand.dotTop : Math.max(1, bg.minY - 3);
    const bandBot = Math.max(bandTop, bg.minY - (bg.minY >= 5 ? 1.35 : 1.05));
    let yTop = Math.max(1.0, bandTop);
    let yBot = Math.max(yTop + 1.2, bandBot);
    if (bg.minY <= 2) {
      yTop = 1.0;
      yBot = 1.35;
    } else if (yBot - yTop < Math.min(2.0, bg.minY - 1.5)) {
      yTop = Math.max(1.0, yBot - Math.max(1.6, lowerH * 0.18));
    }
    const stroke = Math.max(0.5, Math.min(1.45, lowerH * 0.062 * strokeBoost));
    const halfW = Math.max(1.25, Math.min(bg.w * 0.28, (yBot - yTop) * 1.35 + stroke * 1.05));
    // For mixed-case `g` (machado*), center over the top bowl (top 50% of g)
    const gTopEnd = bg.minY + Math.floor(bg.h * 0.5);
    const gCx = isMixedCaseDottedI ? xCenterOfMass(gg, bg.minY, gTopEnd) : (bg.minX + bg.maxX) / 2;
    drawBreve(ggbreve, gCx, yTop, yBot, halfW, stroke, Math.max(235, peakLower));
    writeGlyph(tga, pf, 0xF0, ggbreve);
  }

  // Re-encode TGA & BP8
  const tgaBuf = encodeTgaRle24(tga.w, tga.h, tga.pixels);
  const bp8Buf = encodeBp8(tgaBuf);

  // Full round-trip verification using exact engine decoder & parser
  const verDec = decodeBp8(bp8Buf);
  if (!verDec.data.equals(tgaBuf)) {
    throw new Error(`${fname}: BP8 round-trip mismatch!`);
  }
  const verTga = decodeTga(verDec.data);
  const verPf = parseMonoFont(verTga);
  if (verPf.glyphs.length !== 224) {
    throw new Error(`${fname}: post-patch glyph count ${verPf.glyphs.length} != 224`);
  }
  if (verPf.rowH !== pf.rowH) {
    throw new Error(`${fname}: post-patch rowH changed (${pf.rowH} -> ${verPf.rowH})`);
  }
  // Check every Turkish glyph is non-empty and has no overlapping markers
  const trCodes = [0xC7, 0xE7, 0xD0, 0xF0, 0xDD, 0xFD, 0xD6, 0xF6, 0xDE, 0xFE, 0xDC, 0xFC, 0x49, 0x69];
  for (const c of trCodes) {
    const g = verPf.glyphs[c - 0x20];
    const b = getBounds(readGlyph(verTga, verPf.rowH, g), 16);
    if (!b) throw new Error(`${fname}: Turkish glyph 0x${c.toString(16)} is empty!`);
    const next = c - 0x20 + 1 < 224 ? verPf.glyphs[c - 0x20 + 1] : null;
    if (next && next.rowY === g.rowY && g.x1 >= next.x0) {
      throw new Error(`${fname}: marker overlap at 0x${c.toString(16)}!`);
    }
  }

  fs.writeFileSync(path.join(DST_DIR, fname), bp8Buf);
  return { fname, origLen: raw.length, newLen: bp8Buf.length, blocks: verDec.blocks, iMode, rowH: verPf.rowH };
}

function main() {
  const gameDir = getGameDir(process.argv);
  const dirs = ensureBackup(gameDir);
  SRC_DIR = dirs.bkDir;
  DST_DIR = dirs.monoDir;
  const files = fs.readdirSync(SRC_DIR).filter(f => f.toLowerCase().endsWith('.bp8')).sort();
  console.log(`${files.length} MonoFont .bp8 fontu yamalanacak...`);
  let totalOrig = 0, totalNew = 0;
  for (const f of files) {
    const r = patchFontFile(f);
    totalOrig += r.origLen;
    totalNew += r.newLen;
    console.log(`  OK ${r.fname.padEnd(16)} ${String(r.origLen).padStart(6)} -> ${String(r.newLen).padStart(6)} bayt  blok=${String(r.blocks).padStart(2)}  mod=${r.iMode}`);
  }
  console.log(`\nTamamlandi: ${files.length} font yamalandi ve dogrulandi. (${(totalOrig/1024).toFixed(1)} KB -> ${(totalNew/1024).toFixed(1)} KB)`);
}

if (require.main === module) main();
module.exports = { decodeBp8, encodeBp8, decodeTga, parseMonoFont };
