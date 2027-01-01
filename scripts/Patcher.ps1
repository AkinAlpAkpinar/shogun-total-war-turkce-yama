param(
    [ValidateSet('install', 'restore', 'validate')]
    [string]$Mode = 'install',
    [string]$GameDir = ''
)

$ErrorActionPreference = 'Stop'
$RepoDir = Split-Path -Parent $PSScriptRoot
$PatchJsonPath = Join-Path $RepoDir 'translations\tr_patch.json'

function Find-GameDirectory {
    $candidates = New-Object System.Collections.Generic.List[string]
    $candidates.Add($RepoDir)
    $parent = Split-Path -Parent $RepoDir
    if ($parent) { $candidates.Add($parent) }
    $candidates.Add('C:\Program Files\GOG Galaxy\Games\Total War Shogun 1 Gold')
    $candidates.Add('C:\Program Files (x86)\GOG Galaxy\Games\Total War Shogun 1 Gold')
    $candidates.Add('C:\GOG Games\Total War Shogun 1 Gold')
    $candidates.Add('C:\Program Files (x86)\Steam\steamapps\common\Total War SHOGUN')
    $candidates.Add('C:\Program Files\Steam\steamapps\common\Total War SHOGUN')
    $candidates.Add('C:\Program Files (x86)\Steam\steamapps\common\Shogun Total War - Gold Edition')
    $candidates.Add('C:\Program Files\Steam\steamapps\common\Shogun Total War - Gold Edition')
    $candidates.Add('C:\Program Files (x86)\Steam\steamapps\common\Shogun - Total War')
    $candidates.Add('D:\GOG Games\Total War Shogun 1 Gold')
    $candidates.Add('D:\Games\Total War Shogun 1 Gold')

    # GOG Galaxy & Steam registry keys (if present)
    $regPaths = @(
        'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\1874325037',
        'HKLM:\SOFTWARE\GOG.com\Games\1874325037',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\1874325037_is1',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\1874325037_is1',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 345240'
    )
    foreach ($rp in $regPaths) {
        try {
            if (Test-Path $rp) {
                $item = Get-ItemProperty -Path $rp -ErrorAction SilentlyContinue
                if ($item) {
                    if ($item.path) { $candidates.Add([string]$item.path) }
                    if ($item.InstallLocation) { $candidates.Add([string]$item.InstallLocation) }
                }
            }
        } catch { }
    }

    foreach ($c in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($c)) {
            $trimmed = $c.TrimEnd('\')
            if (Test-Path (Join-Path $trimmed 'ShogunM.exe')) {
                return $trimmed
            }
        }
    }
    return ''
}

function Prompt-GameDirectory {
    $found = Find-GameDirectory
    if ($found) {
        Write-Host ''
        Write-Host 'Oyun klasoru bulundu:' -ForegroundColor Green
        Write-Host "  $found" -ForegroundColor White
        Write-Host ''
        $ans = Read-Host 'Bu klasorde islem yapilsin mi? (E/H, varsayilan E)'
        if ([string]::IsNullOrWhiteSpace($ans) -or $ans.Trim().ToUpperInvariant() -ne 'H') {
            return $found
        }
    }

    # Try graphical folder picker first, fall back to console input
    while ($true) {
        Write-Host ''
        Write-Host "Oyun klasoru secin (ShogunM.exe'nin bulundugu klasor)." -ForegroundColor Yellow
        $modeAns = Read-Host 'Klasor penceresi acilsin mi? (E/H, varsayilan E)'
        if ([string]::IsNullOrWhiteSpace($modeAns) -or $modeAns.Trim().ToUpperInvariant() -ne 'H') {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
                $dlg.Description = "Total War: Shogun 1 Gold klasorunu secin (ShogunM.exe)"
                $dlg.ShowNewFolderButton = $false
                if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                    $picked = $dlg.SelectedPath.TrimEnd('\')
                    if (Test-Path (Join-Path $picked 'ShogunM.exe')) {
                        return $picked
                    }
                    Write-Host "[HATA] Secilen klasorde ShogunM.exe bulunamadi: $picked" -ForegroundColor Red
                    continue
                }
            } catch {
                # Fall through to manual console input
            }
        }

        Write-Host "Lutfen oyun klasoru yolunu yapistirin (veya klasoru bu pencereye surukleyip Enter'a basin):"
        $manual = Read-Host 'Klasor yolu'
        if ($null -eq $manual) { throw 'Islem iptal edildi.' }
        $manual = $manual.Trim().Trim('"').TrimEnd('\')
        if ($manual -and (Test-Path (Join-Path $manual 'ShogunM.exe'))) {
            return $manual
        }
        Write-Host "[HATA] '$manual' icinde ShogunM.exe bulunamadi. Tekrar deneyin." -ForegroundColor Red
    }
}

$csharp = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Web.Script.Serialization;

public static class ShogunTrPatcher
{
    // -----------------------------------------------------------------------
    // Helper types
    // -----------------------------------------------------------------------
    private class TgaImage
    {
        public int W;
        public int H;
        public byte[] Pixels; // top-left origin, BGR 24-bit
    }

    private class GlyphInfo
    {
        public int Code;
        public int RowY;
        public int X0;
        public int X1;
        public int Width;
    }

    private class MonoFontData
    {
        public int RowH;
        public List<GlyphInfo> Glyphs;
    }

    private class GlyphBounds
    {
        public int MinY, MaxY, MinX, MaxX, W, H;
    }

    private class DotBand
    {
        public int DotTop, DotBot, BaseTop;
    }

    private class TextEntry
    {
        public int Index;
        public string Key;
        public int Start;
        public int End;
    }

    // -----------------------------------------------------------------------
    // Unicode -> Windows-1254 (Turkish ANSI) mapping
    // -----------------------------------------------------------------------
    private static readonly Dictionary<int, byte> UniToWin1254 = new Dictionary<int, byte>
    {
        { 0x00C7, 0xC7 }, { 0x00E7, 0xE7 }, // Ç ç
        { 0x011E, 0xD0 }, { 0x011F, 0xF0 }, // Ğ ğ
        { 0x0130, 0xDD }, { 0x0131, 0xFD }, // İ ı
        { 0x00D6, 0xD6 }, { 0x00F6, 0xF6 }, // Ö ö
        { 0x015E, 0xDE }, { 0x015F, 0xFE }, // Ş ş
        { 0x00DC, 0xDC }, { 0x00FC, 0xFC }, // Ü ü
        { 0x00C2, 0xC2 }, { 0x00E2, 0xE2 }, // Â â
        { 0x00CE, 0xCE }, { 0x00EE, 0xEE }, // Î î
        { 0x00DB, 0xDB }, { 0x00FB, 0xFB }, // Û û
        { 0x00C9, 0xC9 }, { 0x00E9, 0xE9 }, // É é
        { 0x00C8, 0xC8 }, { 0x00E8, 0xE8 }, // È è
        { 0x00C0, 0xC0 }, { 0x00E0, 0xE0 }, // À à
        { 0x00C1, 0xC1 }, { 0x00E1, 0xE1 }, // Á á
        { 0x00CD, 0xCD }, { 0x00ED, 0xED }, // Í í
        { 0x00D3, 0xD3 }, { 0x00F3, 0xF3 }, // Ó ó
        { 0x00DA, 0xDA }, { 0x00FA, 0xFA }, // Ú ú
        { 0x00C4, 0xC4 }, { 0x00E4, 0xE4 }, // Ä ä
        { 0x00DF, 0xDF },
        { 0x00D1, 0xD1 }, { 0x00F1, 0xF1 }, // Ñ ñ
        { 0x00CA, 0xCA }, { 0x00EA, 0xEA }, // Ê ê
        { 0x00CB, 0xCB }, { 0x00EB, 0xEB }, // Ë ë
        { 0x00CF, 0xCF }, { 0x00EF, 0xEF }, // Ï ï
        { 0x00D4, 0xD4 }, { 0x00F4, 0xF4 }, // Ô ô
        { 0x00B0, 0xB0 }, { 0x00A9, 0xA9 }, { 0x00AE, 0xAE },
        { 0x2122, 0x99 }, { 0x20AC, 0x80 }
    };

    private static string SanitizeText(string s)
    {
        StringBuilder sb = new StringBuilder(s.Length);
        for (int i = 0; i < s.Length; i++)
        {
            char c = s[i];
            switch ((int)c)
            {
                case 0x2018:
                case 0x2019:
                case 0x201A:
                case 0x2032:
                case 0x201C:
                case 0x201D:
                case 0x201E:
                case 0x2033:
                case 0x0022:
                    sb.Append('\'');
                    break;
                case 0x2013:
                case 0x2014:
                case 0x2212:
                    sb.Append('-');
                    break;
                case 0x2026:
                    sb.Append("...");
                    break;
                case 0x00A0:
                    sb.Append(' ');
                    break;
                case 0x200B:
                case 0x200C:
                case 0x200D:
                case 0xFEFF:
                    break;
                case 0x0100: sb.Append('A'); break;
                case 0x0101: sb.Append('a'); break;
                case 0x0112: sb.Append('E'); break;
                case 0x0113: sb.Append('e'); break;
                case 0x012A: sb.Append('I'); break;
                case 0x012B: sb.Append('i'); break;
                case 0x014C: sb.Append('O'); break;
                case 0x014D: sb.Append('o'); break;
                case 0x016A: sb.Append('U'); break;
                case 0x016B: sb.Append('u'); break;
                default:
                    sb.Append(c);
                    break;
            }
        }
        return sb.ToString();
    }

    private static byte[] EncodeWin1254(string str, string ctx)
    {
        string clean = SanitizeText(str);
        if (clean.Contains("\"}"))
            throw new InvalidOperationException("Yasakli '\"}' dizisi tespit edildi: " + ctx);
        byte[] bytes = new byte[clean.Length];
        for (int i = 0; i < clean.Length; i++)
        {
            int code = (int)clean[i];
            byte mapped;
            if (code < 0x80)
            {
                bytes[i] = (byte)code;
            }
            else if (UniToWin1254.TryGetValue(code, out mapped))
            {
                bytes[i] = mapped;
            }
            else
            {
                throw new InvalidOperationException(string.Format("Windows-1254 kodlanamayan karakter U+{0:X4} ({1})", code, ctx));
            }
        }
        return bytes;
    }

    private static string Hash8(byte[] buf, int offset, int count)
    {
        using (SHA256 sha = SHA256.Create())
        {
            byte[] h = sha.ComputeHash(buf, offset, count);
            return string.Format("{0:x2}{1:x2}{2:x2}{3:x2}", h[0], h[1], h[2], h[3]);
        }
    }

    private static bool BytesEqual(byte[] a, byte[] b)
    {
        if (a.Length != b.Length) return false;
        for (int i = 0; i < a.Length; i++)
            if (a[i] != b[i]) return false;
        return true;
    }

    // -----------------------------------------------------------------------
    // 1. Exact .Bp8 decoder & BPE encoder (engine 8192-byte block limits)
    // -----------------------------------------------------------------------
    private static byte[] DecodeBp8(byte[] buf, out int blocks)
    {
        int pos = 0;
        blocks = 0;
        MemoryStream outMs = new MemoryStream(buf.Length * 3);
        int[] stackCh = new int[4096];
        int[] stackMax = new int[4096];
        byte[] tbl = new byte[256];

        while (pos < buf.Length)
        {
            if (pos + 4 > buf.Length) throw new InvalidDataException("Bozuk BP8 basligi.");
            int w0 = (buf[pos] << 8) | buf[pos + 1];
            int w1 = (buf[pos + 2] << 8) | buf[pos + 3];
            pos += 4;
            bool hasMore = (w0 & 0x8000) != 0;
            int dictCount = (w0 & 0x7FFF) + 1;
            int payloadCount = w1 + 1;
            int blockBytes = 4 + dictCount * 3 + payloadCount;
            if (blockBytes > 8192)
                throw new InvalidDataException(string.Format("BP8 blok {0} sıkıştırılmış boyutu 8192 sınırını aştı: {1}", blocks, blockBytes));
            if (pos + dictCount * 3 + payloadCount > buf.Length)
                throw new InvalidDataException(string.Format("BP8 blok {0} kesik.", blocks));

            int tokOff = pos; pos += dictCount;
            int rightOff = pos; pos += dictCount;
            int leftOff = pos; pos += dictCount;
            int payOff = pos; pos += payloadCount;

            Array.Clear(tbl, 0, 256);
            for (int i = dictCount - 1; i >= 0; i--)
            {
                byte tok = buf[tokOff + i];
                int tag = i ^ 0x80;
                if (tag >= 128 && tbl[tok] == 0) tbl[tok] = (byte)tag;
                else tbl[tok] = 0xFF;
            }

            long blockStart = outMs.Position;
            for (int k = 0; k < payloadCount; k++)
            {
                int sp = 0;
                stackCh[sp] = buf[payOff + k];
                stackMax[sp] = dictCount - 1;
                sp++;
                while (sp > 0)
                {
                    sp--;
                    int ch = stackCh[sp];
                    int maxIdx = stackMax[sp];
                    while (true)
                    {
                        byte t = tbl[ch];
                        if (t == 0)
                        {
                            outMs.WriteByte((byte)ch);
                            break;
                        }
                        int idx;
                        if (t == 0xFF)
                        {
                            idx = maxIdx;
                            while (idx >= 0 && buf[tokOff + idx] != (byte)ch) idx--;
                            if (idx < 0)
                            {
                                outMs.WriteByte((byte)ch);
                                break;
                            }
                        }
                        else
                        {
                            idx = t - 0x80;
                            if (idx > maxIdx)
                            {
                                outMs.WriteByte((byte)ch);
                                break;
                            }
                        }
                        if (sp >= stackCh.Length)
                        {
                            Array.Resize(ref stackCh, stackCh.Length * 2);
                            Array.Resize(ref stackMax, stackMax.Length * 2);
                        }
                        stackCh[sp] = buf[rightOff + idx];
                        stackMax[sp] = idx - 1;
                        sp++;
                        ch = buf[leftOff + idx];
                        maxIdx = idx - 1;
                        if (maxIdx < 0)
                        {
                            outMs.WriteByte((byte)ch);
                            break;
                        }
                    }
                }
            }

            long blockOutLen = outMs.Position - blockStart;
            if (blockOutLen > 8192)
                throw new InvalidDataException(string.Format("BP8 blok {0} açılmış boyutu 8192 sınırını aştı: {1}", blocks, blockOutLen));

            blocks++;
            if (!hasMore) break;
        }
        return outMs.ToArray();
    }

    private static void EncodeBp8Chunk(byte[] src, int offset, int length, bool isLast, MemoryStream outMs)
    {
        bool[] used = new bool[256];
        for (int i = 0; i < length; i++) used[src[offset + i]] = true;
        List<byte> free = new List<byte>(256);
        for (int b = 0; b < 256; b++)
            if (!used[b]) free.Add((byte)b);

        if (free.Count == 0)
        {
            int mid = length >> 1;
            EncodeBp8Chunk(src, offset, mid, false, outMs);
            EncodeBp8Chunk(src, offset + mid, length - mid, isLast, outMs);
            return;
        }

        byte[] data = new byte[length];
        Buffer.BlockCopy(src, offset, data, 0, length);
        int dataLen = length;

        List<byte> tokens = new List<byte>(128);
        List<byte> left = new List<byte>(128);
        List<byte> right = new List<byte>(128);
        int maxDict = free.Count < 128 ? free.Count : 128;
        int[] counts = new int[65536];
        byte[] next = new byte[length];

        for (int iter = 0; iter < maxDict; iter++)
        {
            if (dataLen < 16) break;
            Array.Clear(counts, 0, 65536);
            int bestPair = -1;
            int bestCount = 3;
            for (int i = 0; i < dataLen - 1; i++)
            {
                int pair = (data[i] << 8) | data[i + 1];
                int c = ++counts[pair];
                if (c > bestCount)
                {
                    bestCount = c;
                    bestPair = pair;
                }
            }
            if (bestPair == -1) break;
            byte a = (byte)((bestPair >> 8) & 0xFF);
            byte b = (byte)(bestPair & 0xFF);
            byte tok = free[iter];

            int nLen = 0;
            for (int i = 0; i < dataLen; i++)
            {
                if (i < dataLen - 1 && data[i] == a && data[i + 1] == b)
                {
                    next[nLen++] = tok;
                    i++;
                }
                else
                {
                    next[nLen++] = data[i];
                }
            }
            if (dataLen - nLen <= 3) break;
            byte[] tmp = data;
            data = next;
            next = tmp;
            dataLen = nLen;
            tokens.Add(tok);
            left.Add(a);
            right.Add(b);
        }

        if (tokens.Count == 0)
        {
            tokens.Add(free[0]);
            left.Add(0);
            right.Add(0);
        }

        int dictCount = tokens.Count;
        int payloadCount = dataLen;
        int totalSize = 4 + dictCount * 3 + payloadCount;
        if (totalSize > 8192)
        {
            int mid = length >> 1;
            EncodeBp8Chunk(src, offset, mid, false, outMs);
            EncodeBp8Chunk(src, offset + mid, length - mid, isLast, outMs);
            return;
        }

        int w0 = (isLast ? 0 : 0x8000) | (dictCount - 1);
        int w1 = payloadCount - 1;
        outMs.WriteByte((byte)((w0 >> 8) & 0xFF));
        outMs.WriteByte((byte)(w0 & 0xFF));
        outMs.WriteByte((byte)((w1 >> 8) & 0xFF));
        outMs.WriteByte((byte)(w1 & 0xFF));
        for (int i = 0; i < dictCount; i++) outMs.WriteByte(tokens[i]);
        for (int i = 0; i < dictCount; i++) outMs.WriteByte(right[i]);
        for (int i = 0; i < dictCount; i++) outMs.WriteByte(left[i]);
        outMs.Write(data, 0, payloadCount);
    }

    private static byte[] EncodeBp8(byte[] tgaBuf)
    {
        const int maxChunk = 4096;
        MemoryStream outMs = new MemoryStream(tgaBuf.Length / 2);
        for (int off = 0; off < tgaBuf.Length; off += maxChunk)
        {
            int len = tgaBuf.Length - off;
            if (len > maxChunk) len = maxChunk;
            bool isLast = (off + len) >= tgaBuf.Length;
            EncodeBp8Chunk(tgaBuf, off, len, isLast, outMs);
        }
        return outMs.ToArray();
    }

    // -----------------------------------------------------------------------
    // 2. TGA (type 2 & 10, 24-bit) decoder & encoder
    // -----------------------------------------------------------------------
    private static TgaImage DecodeTga(byte[] buf)
    {
        int idLen = buf[0];
        int imgType = buf[2];
        int w = buf[12] | (buf[13] << 8);
        int h = buf[14] | (buf[15] << 8);
        int bpp = buf[16];
        int desc = buf[17];
        int bytesPerPx = bpp >> 3;
        byte[] pixels = new byte[w * h * 3];
        int src = 18 + idLen;

        if (imgType == 10)
        {
            int px = 0;
            int total = w * h;
            while (px < total)
            {
                int hdr = buf[src++];
                int count = (hdr & 0x7F) + 1;
                if ((hdr & 0x80) != 0)
                {
                    byte b = buf[src], g = buf[src + 1], r = buf[src + 2];
                    src += bytesPerPx;
                    for (int i = 0; i < count; i++, px++)
                    {
                        int d = px * 3;
                        pixels[d] = b; pixels[d + 1] = g; pixels[d + 2] = r;
                    }
                }
                else
                {
                    for (int i = 0; i < count; i++, px++)
                    {
                        int d = px * 3;
                        pixels[d] = buf[src]; pixels[d + 1] = buf[src + 1]; pixels[d + 2] = buf[src + 2];
                        src += bytesPerPx;
                    }
                }
            }
        }
        else if (imgType == 2)
        {
            int total = w * h;
            for (int px = 0; px < total; px++)
            {
                int d = px * 3;
                pixels[d] = buf[src]; pixels[d + 1] = buf[src + 1]; pixels[d + 2] = buf[src + 2];
                src += bytesPerPx;
            }
        }
        else
        {
            throw new InvalidDataException("Desteklenmeyen TGA tipi: " + imgType);
        }

        if ((desc & 0x20) == 0)
        {
            int rb = w * 3;
            byte[] tmp = new byte[rb];
            for (int y = 0; y < (h >> 1); y++)
            {
                int top = y * rb;
                int bot = (h - 1 - y) * rb;
                Buffer.BlockCopy(pixels, top, tmp, 0, rb);
                Buffer.BlockCopy(pixels, bot, pixels, top, rb);
                Buffer.BlockCopy(tmp, 0, pixels, bot, rb);
            }
        }
        return new TgaImage { W = w, H = h, Pixels = pixels };
    }

    private static bool PxEq(byte[] pixels, int p1, int p2)
    {
        return pixels[p1] == pixels[p2] &&
               pixels[p1 + 1] == pixels[p2 + 1] &&
               pixels[p1 + 2] == pixels[p2 + 2];
    }

    private static byte[] EncodeTgaRle24(int w, int h, byte[] pixels)
    {
        MemoryStream ms = new MemoryStream(w * h / 4);
        byte[] hdr = new byte[18];
        hdr[2] = 10;
        hdr[12] = (byte)(w & 0xFF);
        hdr[13] = (byte)((w >> 8) & 0xFF);
        hdr[14] = (byte)(h & 0xFF);
        hdr[15] = (byte)((h >> 8) & 0xFF);
        hdr[16] = 24;
        hdr[17] = 0x20;
        ms.Write(hdr, 0, 18);

        for (int y = 0; y < h; y++)
        {
            int rowStart = y * w * 3;
            int x = 0;
            while (x < w)
            {
                int p = rowStart + x * 3;
                int run = 1;
                while (x + run < w && run < 128 && PxEq(pixels, p, rowStart + (x + run) * 3))
                    run++;

                if (run >= 2)
                {
                    ms.WriteByte((byte)(0x80 | (run - 1)));
                    ms.WriteByte(pixels[p]);
                    ms.WriteByte(pixels[p + 1]);
                    ms.WriteByte(pixels[p + 2]);
                    x += run;
                }
                else
                {
                    int startX = x;
                    int len = 1;
                    x++;
                    while (x < w && len < 128)
                    {
                        int cur = rowStart + x * 3;
                        if (x + 1 < w && PxEq(pixels, cur, cur + 3)) break;
                        len++;
                        x++;
                    }
                    ms.WriteByte((byte)(len - 1));
                    for (int i = 0; i < len; i++)
                    {
                        int q = rowStart + (startX + i) * 3;
                        ms.WriteByte(pixels[q]);
                        ms.WriteByte(pixels[q + 1]);
                        ms.WriteByte(pixels[q + 2]);
                    }
                }
            }
        }
        return ms.ToArray();
    }

    // -----------------------------------------------------------------------
    // 3. MonoFont parser & glyph synthesis
    // -----------------------------------------------------------------------
    private static bool IsPx(TgaImage tga, int x, int y, byte b, byte g, byte r)
    {
        int i = (y * tga.W + x) * 3;
        return tga.Pixels[i] == b && tga.Pixels[i + 1] == g && tga.Pixels[i + 2] == r;
    }

    private static MonoFontData ParseMonoFont(TgaImage tga)
    {
        int rowH = 0;
        for (int y = 1; y < tga.H; y++)
        {
            if (IsPx(tga, 0, y, 255, 255, 255) || IsPx(tga, 0, y, 255, 0, 0))
            {
                rowH = y;
                break;
            }
        }
        if (rowH == 0) throw new InvalidDataException("MonoFont rowH bulunamadi.");

        List<GlyphInfo> glyphs = new List<GlyphInfo>(224);
        bool inGlyph = false;
        int curStart = 0;
        int cy = 0;
        int cx = 0;
        while (glyphs.Count < 224 && cy < tga.H)
        {
            while (cx < tga.W)
            {
                if (IsPx(tga, cx, cy, 255, 255, 255))
                {
                    inGlyph = !inGlyph;
                    if (!inGlyph)
                    {
                        glyphs.Add(new GlyphInfo
                        {
                            Code = 0x20 + glyphs.Count,
                            RowY = cy,
                            X0 = curStart,
                            X1 = cx,
                            Width = cx - curStart + 1
                        });
                        break;
                    }
                    else
                    {
                        curStart = cx;
                    }
                }
                cx++;
            }
            cx++;
            if (cx >= tga.W)
            {
                if (inGlyph)
                {
                    glyphs.Add(new GlyphInfo
                    {
                        Code = 0x20 + glyphs.Count,
                        RowY = cy,
                        X0 = curStart,
                        X1 = curStart,
                        Width = 1
                    });
                }
                cy += rowH;
                cx = 0;
            }
        }
        return new MonoFontData { RowH = rowH, Glyphs = glyphs };
    }

    private static byte[][] ReadGlyph(TgaImage tga, int rowH, GlyphInfo g)
    {
        byte[][] grid = new byte[rowH][];
        for (int dy = 0; dy < rowH; dy++) grid[dy] = new byte[g.Width];
        for (int dy = 1; dy < rowH; dy++)
        {
            for (int dx = 0; dx < g.Width; dx++)
            {
                int i = ((g.RowY + dy) * tga.W + g.X0 + dx) * 3;
                grid[dy][dx] = tga.Pixels[i];
            }
        }
        return grid;
    }

    private static byte[][] CloneGrid(byte[][] src)
    {
        byte[][] dst = new byte[src.Length][];
        for (int y = 0; y < src.Length; y++)
        {
            dst[y] = new byte[src[y].Length];
            Buffer.BlockCopy(src[y], 0, dst[y], 0, src[y].Length);
        }
        return dst;
    }

    private static byte[][] NewGrid(int rowH, int w)
    {
        byte[][] dst = new byte[rowH][];
        for (int y = 0; y < rowH; y++) dst[y] = new byte[w];
        return dst;
    }

    private static GlyphBounds GetBounds(byte[][] grid, int threshold)
    {
        int H = grid.Length;
        int W = grid[0].Length;
        int minY = H, maxY = -1, minX = W, maxX = -1;
        for (int y = 1; y < H; y++)
        {
            for (int x = 0; x < W; x++)
            {
                if (grid[y][x] >= threshold)
                {
                    if (y < minY) minY = y;
                    if (y > maxY) maxY = y;
                    if (x < minX) minX = x;
                    if (x > maxX) maxX = x;
                }
            }
        }
        if (maxY < 0) return null;
        return new GlyphBounds { MinY = minY, MaxY = maxY, MinX = minX, MaxX = maxX, W = maxX - minX + 1, H = maxY - minY + 1 };
    }

    private static int MaxVal(byte[][] grid, int y0, int y1)
    {
        int m = 0;
        int s = Math.Max(1, y0);
        int e = Math.Min(grid.Length - 1, y1);
        for (int y = s; y <= e; y++)
            for (int x = 0; x < grid[y].Length; x++)
                if (grid[y][x] > m) m = grid[y][x];
        return m > 0 ? m : 255;
    }

    private static double XCenterOfMass(byte[][] grid, int y0, int y1)
    {
        double sumX = 0, sumW = 0;
        int s = Math.Max(1, y0);
        int e = Math.Min(grid.Length - 1, y1);
        for (int y = s; y <= e; y++)
        {
            for (int x = 0; x < grid[y].Length; x++)
            {
                int v = grid[y][x];
                if (v > 0)
                {
                    sumX += x * v;
                    sumW += v;
                }
            }
        }
        return sumW > 0 ? sumX / sumW : (grid[0].Length - 1) / 2.0;
    }

    private static DotBand ExtractDotBand(byte[][] accentGrid, byte[][] baseGrid)
    {
        GlyphBounds ab = GetBounds(accentGrid, 16);
        GlyphBounds bb = GetBounds(baseGrid, 16);
        if (ab == null || bb == null || ab.MinY >= bb.MinY) return null;
        int dotTop = ab.MinY;
        int dotBot = Math.Min(ab.MaxY, bb.MinY - 1);
        while (dotBot > dotTop)
        {
            bool any = false;
            for (int x = 0; x < accentGrid[0].Length; x++)
            {
                if (accentGrid[dotBot][x] >= 16) { any = true; break; }
            }
            if (any) break;
            dotBot--;
        }
        return new DotBand { DotTop = dotTop, DotBot = dotBot, BaseTop = bb.MinY };
    }

    private static bool HasDotGap(byte[][] iGrid)
    {
        GlyphBounds b = GetBounds(iGrid, 16);
        if (b == null) return false;
        int count = b.MaxY - b.MinY + 1;
        int[] maxRow = new int[count];
        for (int idx = 0; idx < count; idx++)
        {
            int y = b.MinY + idx;
            int mx = 0;
            for (int x = 0; x < iGrid[0].Length; x++)
                if (iGrid[y][x] > mx) mx = iGrid[y][x];
            maxRow[idx] = mx;
        }
        int midY = b.MinY + (int)((b.MaxY - b.MinY) * 0.48);
        for (int idx = 1; idx < count - 1; idx++)
        {
            int y = b.MinY + idx;
            if (y <= midY && maxRow[idx] < 24)
            {
                bool above = false, below = false;
                for (int q = 0; q < idx; q++) if (maxRow[q] >= 64) { above = true; break; }
                for (int q = idx + 1; q < count; q++) if (maxRow[q] >= 64) { below = true; break; }
                if (above && below) return true;
            }
        }
        return false;
    }

    private static int JsRound(double v)
    {
        return (int)Math.Floor(v + 0.5);
    }

    private static void DrawDot(byte[][] grid, double cx, double cy, double rx, double ry, int peak)
    {
        int H = grid.Length;
        int W = grid[0].Length;
        int y0 = Math.Max(1, (int)Math.Floor(cy - ry - 1));
        int y1 = Math.Min(H - 1, (int)Math.Ceiling(cy + ry + 1));
        int x0 = Math.Max(0, (int)Math.Floor(cx - rx - 1));
        int x1 = Math.Min(W - 1, (int)Math.Ceiling(cx + rx + 1));
        for (int y = y0; y <= y1; y++)
        {
            for (int x = x0; x <= x1; x++)
            {
                int hit = 0;
                for (int sy = 0; sy < 4; sy++)
                {
                    double py = y + (sy + 0.5) / 4.0 - 0.5;
                    double ny = (py - cy) / ry;
                    for (int sx = 0; sx < 4; sx++)
                    {
                        double px = x + (sx + 0.5) / 4.0 - 0.5;
                        double nx = (px - cx) / rx;
                        if (nx * nx + ny * ny <= 1.0) hit++;
                    }
                }
                if (hit > 0)
                {
                    int val = JsRound((hit / 16.0) * peak);
                    if (val > grid[y][x]) grid[y][x] = (byte)val;
                }
            }
        }
    }

    private static void DrawBreve(byte[][] grid, double cx, double yTop, double yBot, double halfWidth, double stroke, int peak)
    {
        int H = grid.Length;
        int W = grid[0].Length;
        int minY = Math.Max(1, (int)Math.Floor(yTop - stroke - 1));
        int maxY = Math.Min(H - 1, (int)Math.Ceiling(yBot + stroke + 1));
        int minX = Math.Max(0, (int)Math.Floor(cx - halfWidth - stroke - 1));
        int maxX = Math.Min(W - 1, (int)Math.Ceiling(cx + halfWidth + stroke + 1));

        double depth = Math.Max(1.35, yBot - yTop);
        const int samples = 48;
        double[] pxs = new double[samples + 1];
        double[] pys = new double[samples + 1];
        double[] pr2 = new double[samples + 1];
        for (int i = 0; i <= samples; i++)
        {
            double u = -1.0 + (2.0 * i) / samples;
            pxs[i] = cx + u * halfWidth;
            pys[i] = yBot - depth * Math.Pow(Math.Abs(u), 2.0);
            double r = stroke * (1.18 - 0.48 * u * u);
            pr2[i] = r * r;
        }

        for (int y = minY; y <= maxY; y++)
        {
            for (int x = minX; x <= maxX; x++)
            {
                int hit = 0;
                for (int sy = 0; sy < 4; sy++)
                {
                    double py = y + (sy + 0.5) / 4.0 - 0.5;
                    for (int sx = 0; sx < 4; sx++)
                    {
                        double px = x + (sx + 0.5) / 4.0 - 0.5;
                        for (int i = 0; i <= samples; i++)
                        {
                            double dx = px - pxs[i];
                            double dy = py - pys[i];
                            if (dx * dx + dy * dy <= pr2[i])
                            {
                                hit++;
                                break;
                            }
                        }
                    }
                }
                if (hit > 0)
                {
                    int val = JsRound((hit / 16.0) * peak);
                    if (val > grid[y][x]) grid[y][x] = (byte)val;
                }
            }
        }
    }

    private static byte[][] CompositeCedilla(byte[][] baseGrid, byte[][] cedSrcGrid, byte[][] plainRefGrid)
    {
        GlyphBounds baseB = GetBounds(baseGrid, 16);
        GlyphBounds refB = GetBounds(plainRefGrid, 16);
        GlyphBounds cedB = GetBounds(cedSrcGrid, 16);
        int rowH = baseGrid.Length;
        byte[][] outG = CloneGrid(baseGrid);
        if (baseB == null || refB == null || cedB == null) return outG;

        int cutY = Math.Max(1, refB.MaxY - 1);
        if (cedB.MaxY <= refB.MaxY) return outG;

        int botStart = baseB.MinY + (int)((baseB.MaxY - baseB.MinY) * 0.65);
        double baseBotCx = XCenterOfMass(baseGrid, botStart, baseB.MaxY);

        int joinY0 = refB.MaxY;
        int joinY1 = Math.Min(cedB.MaxY, refB.MaxY + 2);
        double cedCx = XCenterOfMass(cedSrcGrid, joinY0, joinY1);

        int shiftX = JsRound(baseBotCx - cedCx);
        int shiftY = baseB.MaxY - refB.MaxY;

        for (int y = cutY; y <= cedB.MaxY; y++)
        {
            int dy = y + shiftY;
            if (dy < 1 || dy >= rowH) continue;
            for (int x = 0; x < cedSrcGrid[0].Length; x++)
            {
                byte v = cedSrcGrid[y][x];
                if (v == 0) continue;
                if (y < refB.MaxY && x < plainRefGrid[y].Length && plainRefGrid[y][x] >= 32)
                {
                    if (Math.Abs(x - cedCx) > Math.Max(2.0, baseB.W * 0.25)) continue;
                }
                int dx = x + shiftX;
                if (dx >= 0 && dx < outG[0].Length && v > outG[dy][dx])
                    outG[dy][dx] = v;
            }
        }
        return outG;
    }

    private static int GetAvailableWidth(TgaImage tga, MonoFontData pf, int code)
    {
        int idx = code - 0x20;
        GlyphInfo g = pf.Glyphs[idx];
        GlyphInfo next = (idx + 1 < pf.Glyphs.Count) ? pf.Glyphs[idx + 1] : null;
        int maxX = (next != null && next.RowY == g.RowY) ? (next.X0 - 2) : (tga.W - 2);
        return maxX - g.X0 + 1;
    }

    private static byte[][] PadGlyph(byte[][] grid, int minWidth)
    {
        int curW = grid[0].Length;
        if (curW >= minWidth) return CloneGrid(grid);
        int padLeft = (minWidth - curW) / 2;
        byte[][] outG = NewGrid(grid.Length, minWidth);
        for (int y = 1; y < grid.Length; y++)
            Buffer.BlockCopy(grid[y], 0, outG[y], padLeft, curW);
        return outG;
    }

    private static void WriteGlyph(TgaImage tga, MonoFontData pf, int code, byte[][] grid)
    {
        int idx = code - 0x20;
        GlyphInfo g = pf.Glyphs[idx];
        GlyphInfo next = (idx + 1 < pf.Glyphs.Count) ? pf.Glyphs[idx + 1] : null;
        int cellX0 = g.X0;
        int maxX = (next != null && next.RowY == g.RowY) ? (next.X0 - 2) : (tga.W - 2);
        int newW = grid[0].Length;
        if (cellX0 + newW - 1 > maxX)
            throw new InvalidOperationException(string.Format("Glif 0x{0:X2} genisligi siniri asti.", code));

        int clearEndX = Math.Min(Math.Max(g.X1, cellX0 + newW - 1), maxX);
        for (int x = cellX0; x <= clearEndX; x++)
        {
            int i = (g.RowY * tga.W + x) * 3;
            tga.Pixels[i] = 0; tga.Pixels[i + 1] = 0; tga.Pixels[i + 2] = 0;
        }
        for (int dy = 1; dy < pf.RowH; dy++)
        {
            int y = g.RowY + dy;
            if (y >= tga.H) break;
            for (int x = cellX0; x <= maxX; x++)
            {
                int i = (y * tga.W + x) * 3;
                tga.Pixels[i] = 0; tga.Pixels[i + 1] = 0; tga.Pixels[i + 2] = 0;
            }
        }
        for (int dy = 1; dy < pf.RowH; dy++)
        {
            int y = g.RowY + dy;
            if (y >= tga.H) break;
            for (int dx = 0; dx < newW; dx++)
            {
                byte v = grid[dy][dx];
                int i = (y * tga.W + cellX0 + dx) * 3;
                tga.Pixels[i] = v; tga.Pixels[i + 1] = v; tga.Pixels[i + 2] = v;
            }
        }
        int m0 = (g.RowY * tga.W + cellX0) * 3;
        int m1 = (g.RowY * tga.W + cellX0 + newW - 1) * 3;
        tga.Pixels[m0] = 255; tga.Pixels[m0 + 1] = 255; tga.Pixels[m0 + 2] = 255;
        tga.Pixels[m1] = 255; tga.Pixels[m1 + 1] = 255; tga.Pixels[m1 + 2] = 255;

        g.X1 = cellX0 + newW - 1;
        g.Width = newW;
    }

    private static void EnsureBackup(string gameDir)
    {
        string srcLoc = Path.Combine(gameDir, "Loc", "Eng");
        string bkLoc = Path.Combine(gameDir, "TurkishMod_Backup", "Loc", "Eng");
        if (!Directory.Exists(srcLoc))
            throw new DirectoryNotFoundException("Loc\\Eng klasoru bulunamadi: " + srcLoc);

        if (!File.Exists(Path.Combine(bkLoc, "Frontend.txt")))
        {
            Directory.CreateDirectory(bkLoc);
            foreach (string sp in Directory.GetFiles(srcLoc))
                File.Copy(sp, Path.Combine(bkLoc, Path.GetFileName(sp)), true);
            Console.WriteLine("Orijinal Loc\\Eng yedeklendi -> " + bkLoc);
        }
        else
        {
            Console.WriteLine("Mevcut Loc\\Eng yedegi kullaniliyor.");
        }

        string srcMono = Path.Combine(gameDir, "MonoFont");
        string bkMono = Path.Combine(gameDir, "TurkishMod_Backup", "MonoFont");
        if (!Directory.Exists(srcMono))
            throw new DirectoryNotFoundException("MonoFont klasoru bulunamadi: " + srcMono);

        bool hasFontBk = false;
        if (Directory.Exists(bkMono))
        {
            foreach (string f in Directory.GetFiles(bkMono))
                if (f.EndsWith(".bp8", StringComparison.OrdinalIgnoreCase)) { hasFontBk = true; break; }
        }
        if (!hasFontBk)
        {
            Directory.CreateDirectory(bkMono);
            foreach (string sp in Directory.GetFiles(srcMono))
                if (sp.EndsWith(".bp8", StringComparison.OrdinalIgnoreCase))
                    File.Copy(sp, Path.Combine(bkMono, Path.GetFileName(sp)), true);
            Console.WriteLine("Orijinal MonoFont yedeklendi -> " + bkMono);
        }
        else
        {
            Console.WriteLine("Mevcut MonoFont yedegi kullaniliyor.");
        }
    }

    private static void PatchAllFonts(string gameDir)
    {
        string bkMono = Path.Combine(gameDir, "TurkishMod_Backup", "MonoFont");
        string dstMono = Path.Combine(gameDir, "MonoFont");
        List<string> fontFiles = new List<string>();
        foreach (string f in Directory.GetFiles(bkMono))
            if (f.EndsWith(".bp8", StringComparison.OrdinalIgnoreCase)) fontFiles.Add(Path.GetFileName(f));
        fontFiles.Sort(StringComparer.Ordinal);

        Console.WriteLine(string.Format("\n[1/3] {0} MonoFont .bp8 dosyasi yamalanip dogrulaniyor...", fontFiles.Count));
        long totalOrig = 0, totalNew = 0;

        foreach (string fname in fontFiles)
        {
            byte[] raw = File.ReadAllBytes(Path.Combine(bkMono, fname));
            totalOrig += raw.Length;
            int decBlocks;
            byte[] tgaRaw = DecodeBp8(raw, out decBlocks);
            TgaImage tga = DecodeTga(tgaRaw);
            MonoFontData pf = ParseMonoFont(tga);
            if (pf.Glyphs.Count != 224)
                throw new InvalidDataException(fname + ": beklenen 224 glif yerine " + pf.Glyphs.Count);

            byte[][] gC = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x43 - 0x20]);
            byte[][] gc = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x63 - 0x20]);
            byte[][] gCced = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xC7 - 0x20]);
            byte[][] gcced = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xE7 - 0x20]);
            byte[][] gG = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x47 - 0x20]);
            byte[][] gg = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x67 - 0x20]);
            byte[][] gI = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x49 - 0x20]);
            byte[][] gi = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x69 - 0x20]);
            byte[][] gIdia = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xCF - 0x20]);
            byte[][] gidia = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xEF - 0x20]);
            byte[][] gO = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x4F - 0x20]);
            byte[][] go = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x6F - 0x20]);
            byte[][] gOdia = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xD6 - 0x20]);
            byte[][] godia = ReadGlyph(tga, pf.RowH, pf.Glyphs[0xF6 - 0x20]);
            byte[][] gS = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x53 - 0x20]);
            byte[][] gs = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x73 - 0x20]);
            byte[][] gr = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x72 - 0x20]);
            byte[][] gn = ReadGlyph(tga, pf.RowH, pf.Glyphs[0x6E - 0x20]);

            GlyphBounds bG = GetBounds(gG, 16);
            GlyphBounds bg = GetBounds(gg, 16);
            GlyphBounds bI = GetBounds(gI, 16);
            GlyphBounds bi = GetBounds(gi, 16);
            GlyphBounds bO = GetBounds(gO, 16);
            GlyphBounds bo = GetBounds(go, 16);
            GlyphBounds br = GetBounds(gr, 48);
            GlyphBounds bn = GetBounds(gn, 48);

            int peakUpper = MaxVal(gOdia, 1, bO != null ? bO.MinY : 4);
            int peakLower = MaxVal(godia, 1, bo != null ? bo.MinY : 4);
            DotBand upperBand = ExtractDotBand(gOdia, gO) ?? ExtractDotBand(gIdia, gI);
            DotBand lowerBand = ExtractDotBand(godia, go) ?? ExtractDotBand(gidia, gi);
            int upperH = bO != null ? bO.H : 12;
            int lowerH = bo != null ? bo.H : 10;

            // 1. Ş & ş
            WriteGlyph(tga, pf, 0xDE, CompositeCedilla(gS, gCced, gC));
            WriteGlyph(tga, pf, 0xFE, CompositeCedilla(gs, gcced, gc));

            // 2. İ
            {
                int avail = GetAvailableWidth(tga, pf, 0xDD);
                int dotTop = upperBand != null ? upperBand.DotTop : Math.Max(1, bI.MinY - 3);
                int dotBot = upperBand != null ? upperBand.DotBot : Math.Max(1, bI.MinY - 1);
                int bandH = Math.Max(1, dotBot - dotTop + 1);
                double maxBot = Math.Max(1.0, bI.MinY - (bI.MinY >= 4 ? 1.35 : 0.9));
                double cy = (dotTop + dotBot) / 2.0;
                double ry = Math.Max(0.58, Math.Min(bandH * 0.52, upperH * 0.11));
                double rx = Math.Max(0.62, Math.Min(ry * 1.12, upperH * 0.12));
                if (cy + ry > maxBot) cy = Math.Max(1.0 + ry * 0.65, maxBot - ry * 0.7);
                if (cy - ry < 0.75)
                {
                    cy = Math.Max(1.0, (1.0 + Math.Max(1, bI.MinY - 1)) / 2.0);
                    ry = Math.Max(0.55, Math.Min(ry, Math.Max(0.55, cy - 0.7)));
                    rx = Math.Max(0.62, rx);
                }
                int needW = Math.Min(avail, Math.Max(gI[0].Length, (int)Math.Ceiling(rx * 2.0 + 2.0)));
                byte[][] gIdot = PadGlyph(gI, needW);
                double stemCx = XCenterOfMass(gIdot, bI.MinY + 1, bI.MaxY - 1);
                DrawDot(gIdot, stemCx, cy, rx, ry, Math.Max(230, peakUpper));
                WriteGlyph(tga, pf, 0xDD, gIdot);
            }

            // 3. ı & i
            bool isMixedCase = fname.ToLowerInvariant().StartsWith("machado") ||
                               HasDotGap(gi) ||
                               (br != null && bi != null && bi.MinY + 1 < br.MinY && bn != null && bi.MinY + 1 < bn.MinY);
            if (isMixedCase)
            {
                int xHeightTop = br != null ? br.MinY : (bn != null ? bn.MinY : bi.MinY + 2);
                byte[][] giDotless = CloneGrid(gi);
                for (int y = 1; y < xHeightTop; y++) Array.Clear(giDotless[y], 0, giDotless[y].Length);
                WriteGlyph(tga, pf, 0xFD, giDotless);
            }
            else
            {
                WriteGlyph(tga, pf, 0xFD, CloneGrid(gi));
                int availI = GetAvailableWidth(tga, pf, 0x69);
                int dotTop = lowerBand != null ? lowerBand.DotTop : Math.Max(1, bi.MinY - 3);
                int dotBot = lowerBand != null ? lowerBand.DotBot : Math.Max(1, bi.MinY - 1);
                int bandH = Math.Max(1, dotBot - dotTop + 1);
                double maxBot = Math.Max(1.0, bi.MinY - (bi.MinY >= 4 ? 1.25 : 0.85));
                double cy = (dotTop + dotBot) / 2.0;
                double ry = Math.Max(0.55, Math.Min(bandH * 0.5, lowerH * 0.12));
                double rx = Math.Max(0.58, Math.Min(ry * 1.12, lowerH * 0.13));
                if (cy + ry > maxBot) cy = Math.Max(1.0 + ry * 0.65, maxBot - ry * 0.7);
                if (cy - ry < 0.75)
                {
                    cy = Math.Max(1.0, (1.0 + Math.Max(1, bi.MinY - 1)) / 2.0);
                    ry = Math.Max(0.55, Math.Min(ry, Math.Max(0.55, cy - 0.7)));
                    rx = Math.Max(0.58, rx);
                }
                int needW = Math.Min(availI, Math.Max(gi[0].Length, (int)Math.Ceiling(rx * 2.0 + 2.0)));
                byte[][] giDotted = PadGlyph(gi, needW);
                double stemCx = XCenterOfMass(giDotted, bi.MinY + 1, bi.MaxY - 1);
                DrawDot(giDotted, stemCx, cy, rx, ry, Math.Max(230, peakLower));
                WriteGlyph(tga, pf, 0x69, giDotted);
            }

            // 4. Ğ
            bool isBold = fname.ToLowerInvariant().StartsWith("copperb");
            double strokeBoost = isBold ? 1.28 : 1.0;
            {
                byte[][] gGbreve = CloneGrid(gG);
                int bandTop = upperBand != null ? upperBand.DotTop : Math.Max(1, bG.MinY - 3);
                double bandBot = Math.Max((double)bandTop, bG.MinY - (bG.MinY >= 5 ? 1.4 : 1.05));
                double yTop = Math.Max(1.0, (double)bandTop);
                double yBot = Math.Max(yTop + 1.2, bandBot);
                if (bG.MinY <= 2) { yTop = 1.0; yBot = 1.35; }
                else if (yBot - yTop < Math.Min(2.1, bG.MinY - 1.5)) yTop = Math.Max(1.0, yBot - Math.Max(1.7, upperH * 0.17));
                double stroke = Math.Max(0.52, Math.Min(1.55, upperH * 0.058 * strokeBoost));
                double halfW = Math.Max(1.35, Math.Min(bG.W * 0.28, (yBot - yTop) * 1.35 + stroke * 1.15));
                double gCx = (bG.MinX + bG.MaxX) / 2.0;
                DrawBreve(gGbreve, gCx, yTop, yBot, halfW, stroke, Math.Max(235, peakUpper));
                WriteGlyph(tga, pf, 0xD0, gGbreve);
            }

            // 5. ğ
            {
                byte[][] ggbreve = CloneGrid(gg);
                int bandTop = lowerBand != null ? lowerBand.DotTop : Math.Max(1, bg.MinY - 3);
                double bandBot = Math.Max((double)bandTop, bg.MinY - (bg.MinY >= 5 ? 1.35 : 1.05));
                double yTop = Math.Max(1.0, (double)bandTop);
                double yBot = Math.Max(yTop + 1.2, bandBot);
                if (bg.MinY <= 2) { yTop = 1.0; yBot = 1.35; }
                else if (yBot - yTop < Math.Min(2.0, bg.MinY - 1.5)) yTop = Math.Max(1.0, yBot - Math.Max(1.6, lowerH * 0.18));
                double stroke = Math.Max(0.5, Math.Min(1.45, lowerH * 0.062 * strokeBoost));
                double halfW = Math.Max(1.25, Math.Min(bg.W * 0.28, (yBot - yTop) * 1.35 + stroke * 1.05));
                int gTopEnd = bg.MinY + (int)(bg.H * 0.5);
                double gCx = isMixedCase ? XCenterOfMass(gg, bg.MinY, gTopEnd) : (bg.MinX + bg.MaxX) / 2.0;
                DrawBreve(ggbreve, gCx, yTop, yBot, halfW, stroke, Math.Max(235, peakLower));
                WriteGlyph(tga, pf, 0xF0, ggbreve);
            }

            byte[] tgaOut = EncodeTgaRle24(tga.W, tga.H, tga.Pixels);
            byte[] bp8Out = EncodeBp8(tgaOut);
            int verBlocks;
            byte[] verTgaRaw = DecodeBp8(bp8Out, out verBlocks);
            if (!BytesEqual(tgaOut, verTgaRaw))
                throw new InvalidDataException(fname + ": BP8 donusum dogrulamasi basarisiz!");

            File.WriteAllBytes(Path.Combine(dstMono, fname), bp8Out);
            totalNew += bp8Out.Length;
        }
        Console.WriteLine(string.Format("  OK: {0} font yamalandi ({1:F1} KB -> {2:F1} KB).", fontFiles.Count, totalOrig / 1024.0, totalNew / 1024.0));
    }

    // -----------------------------------------------------------------------
    // 4. Byte-level localization lexer & Windows-1254 patcher
    // -----------------------------------------------------------------------
    private static List<TextEntry> LexByteRanges(byte[] buf)
    {
        List<TextEntry> entries = new List<TextEntry>();
        int i = 0;
        int n = buf.Length;
        string lastKey = "";
        while (i < n)
        {
            if (i + 1 < n && buf[i] == 0x2F && buf[i + 1] == 0x2F)
            {
                while (i < n && buf[i] != 0x0A) i++;
                if (i < n) i++;
                continue;
            }
            if (i + 1 < n && buf[i] == 0x5B && buf[i + 1] == 0x22)
            {
                int j = i + 2;
                while (j + 1 < n && !(buf[j] == 0x22 && buf[j + 1] == 0x5D)) j++;
                if (j + 1 < n)
                {
                    lastKey = Encoding.GetEncoding(28591).GetString(buf, i + 2, j - (i + 2));
                    i = j + 2;
                    continue;
                }
            }
            if (i + 1 < n && buf[i] == 0x7B && buf[i + 1] == 0x22)
            {
                int start = i + 2;
                int j = start;
                while (j + 1 < n && !(buf[j] == 0x22 && buf[j + 1] == 0x7D)) j++;
                if (j + 1 < n)
                {
                    entries.Add(new TextEntry { Index = entries.Count, Key = lastKey, Start = start, End = j });
                    i = j + 2;
                    continue;
                }
            }
            i++;
        }
        return entries;
    }

    private static void ApplyAllTexts(string gameDir, string patchJsonPath)
    {
        Console.WriteLine("\n[2/3] Turkce metin dosyalari yaziliyor (Windows-1254)...");
        string bkLoc = Path.Combine(gameDir, "TurkishMod_Backup", "Loc", "Eng");
        string dstLoc = Path.Combine(gameDir, "Loc", "Eng");

        JavaScriptSerializer ser = new JavaScriptSerializer();
        ser.MaxJsonLength = 67108864;
        Dictionary<string, object> root = (Dictionary<string, object>)ser.DeserializeObject(File.ReadAllText(patchJsonPath, Encoding.UTF8));
        Dictionary<string, object> filesObj = (Dictionary<string, object>)root["files"];

        string[] bkFiles = Directory.GetFiles(bkLoc);
        Array.Sort(bkFiles, delegate(string a, string b) { return string.CompareOrdinal(Path.GetFileName(a), Path.GetFileName(b)); });

        int patchedFiles = 0, totalReps = 0, hashWarnings = 0, skippedKeys = 0;
        byte[] splitBytes = Encoding.ASCII.GetBytes("\"}\r\n@{\"");

        foreach (string srcPath in bkFiles)
        {
            string fname = Path.GetFileName(srcPath);
            string dstPath = Path.Combine(dstLoc, fname);
            byte[] srcBuf = File.ReadAllBytes(srcPath);

            object rawList;
            if (!filesObj.TryGetValue(fname, out rawList))
            {
                File.Copy(srcPath, dstPath, true);
                continue;
            }

            object[] patchList = (object[])rawList;
            Dictionary<int, Dictionary<string, object>> byIdx = new Dictionary<int, Dictionary<string, object>>(patchList.Length);
            foreach (object o in patchList)
            {
                Dictionary<string, object> item = (Dictionary<string, object>)o;
                byIdx[Convert.ToInt32(item["i"])] = item;
            }

            List<TextEntry> entries = LexByteRanges(srcBuf);
            MemoryStream outMs = new MemoryStream(srcBuf.Length + 8192);
            int cursor = 0;
            int fileReps = 0;

            foreach (TextEntry e in entries)
            {
                Dictionary<string, object> rep;
                if (!byIdx.TryGetValue(e.Index, out rep)) continue;

                string expectedKey = (string)rep["k"];
                if (expectedKey != e.Key)
                {
                    Console.WriteLine(string.Format("  [UYARI] Anahtar uyusmadi: {0}[{1}]", fname, e.Index));
                    skippedKeys++;
                    continue;
                }

                string srcHash = Hash8(srcBuf, e.Start, e.End - e.Start);
                if (srcHash != (string)rep["h"]) hashWarnings++;

                byte[] encoded;
                object splitFlag;
                if (rep.TryGetValue("split", out splitFlag) && Convert.ToBoolean(splitFlag))
                {
                    byte[] e1 = EncodeWin1254((string)rep["t1"], fname + "[" + e.Index + "]a");
                    byte[] e2 = EncodeWin1254((string)rep["t2"], fname + "[" + e.Index + "]b");
                    encoded = new byte[e1.Length + splitBytes.Length + e2.Length];
                    Buffer.BlockCopy(e1, 0, encoded, 0, e1.Length);
                    Buffer.BlockCopy(splitBytes, 0, encoded, e1.Length, splitBytes.Length);
                    Buffer.BlockCopy(e2, 0, encoded, e1.Length + splitBytes.Length, e2.Length);
                }
                else
                {
                    encoded = EncodeWin1254((string)rep["t"], fname + "[" + e.Index + "]");
                }

                outMs.Write(srcBuf, cursor, e.Start - cursor);
                outMs.Write(encoded, 0, encoded.Length);
                cursor = e.End;
                fileReps++;
                totalReps++;
            }

            outMs.Write(srcBuf, cursor, srcBuf.Length - cursor);
            File.WriteAllBytes(dstPath, outMs.ToArray());
            patchedFiles++;
            Console.WriteLine(string.Format("  OK {0,-20} {1,4} girdi", fname, fileReps));
        }

        File.WriteAllText(Path.Combine(gameDir, "lang.cfg"), "0\r\n", Encoding.ASCII);
        Console.WriteLine(string.Format("  Toplam: {0} dosya, {1} girdi guncellendi.", patchedFiles, totalReps));
        if (hashWarnings > 0) Console.WriteLine(string.Format("  [NOT] {0} girdide farkli surum hash'i goruldu (anahtarla uygulandi).", hashWarnings));
        if (skippedKeys > 0) Console.WriteLine(string.Format("  [UYARI] {0} girdi atlandi.", skippedKeys));
    }

    // -----------------------------------------------------------------------
    // 5. Validation & Restore
    // -----------------------------------------------------------------------
    private static int CountSub(string s, string sub)
    {
        int c = 0, p = 0;
        while ((p = s.IndexOf(sub, p, StringComparison.Ordinal)) != -1) { c++; p += sub.Length; }
        return c;
    }

    public static void Validate(string gameDir)
    {
        Console.WriteLine("\n[3/3] Dosyalar dogrulaniyor...");
        string bkLoc = Path.Combine(gameDir, "TurkishMod_Backup", "Loc", "Eng");
        string dstLoc = Path.Combine(gameDir, "Loc", "Eng");
        string monoDir = Path.Combine(gameDir, "MonoFont");
        Encoding lat1 = Encoding.GetEncoding(28591);
        string[] specs = new string[] { "%s", "%d", "%C", "%G", "%k", "%%" };
        List<string> errors = new List<string>();
        int totalChecked = 0;

        string[] bkFiles = Directory.GetFiles(bkLoc);
        Array.Sort(bkFiles, delegate(string a, string b) { return string.CompareOrdinal(Path.GetFileName(a), Path.GetFileName(b)); });

        foreach (string bkPath in bkFiles)
        {
            string fname = Path.GetFileName(bkPath);
            byte[] bkBuf = File.ReadAllBytes(bkPath);
            byte[] curBuf = File.ReadAllBytes(Path.Combine(dstLoc, fname));
            if (!fname.EndsWith(".txt", StringComparison.OrdinalIgnoreCase))
            {
                if (!BytesEqual(bkBuf, curBuf)) errors.Add("Metin disi dosya degismis: " + fname);
                continue;
            }
            List<TextEntry> a = LexByteRanges(bkBuf);
            List<TextEntry> b = LexByteRanges(curBuf);
            bool isFixedSplit = (fname == "changes.txt" && b.Count == a.Count + 1);
            if (!isFixedSplit && a.Count != b.Count)
            {
                errors.Add(string.Format("{0}: girdi sayisi uyusmuyor ({1} vs {2})", fname, a.Count, b.Count));
                continue;
            }
            int offset = 0;
            for (int i = 0; i < a.Count; i++)
            {
                totalChecked++;
                if (isFixedSplit && i == 1063)
                {
                    if (a[i].Key != "post_maintained_alliance_waffle" ||
                        b[i].Key != "post_maintained_alliance_waffle" ||
                        b[i + 1].Key != "post_maintained_alliance_waffle")
                    {
                        errors.Add(fname + "[1063]: beklenmedik satir bolmesi");
                        break;
                    }
                    offset = 1;
                    continue;
                }
                TextEntry bi = b[i + offset];
                if (a[i].Key != bi.Key)
                {
                    errors.Add(string.Format("{0}[{1}]: anahtar kaymasi", fname, i));
                    break;
                }
                string sa = lat1.GetString(bkBuf, a[i].Start, a[i].End - a[i].Start);
                string sb = lat1.GetString(curBuf, bi.Start, bi.End - bi.Start);
                foreach (string sp in specs)
                {
                    if (CountSub(sa, sp) != CountSub(sb, sp))
                        errors.Add(string.Format("{0}[{1}] ({2}): format {3} uyusmuyor", fname, i, a[i].Key, sp));
                }
                for (int k = bi.Start; k < bi.End - 1; k++)
                {
                    byte b0 = curBuf[k];
                    byte b1 = curBuf[k + 1];
                    if ((b0 == 0xC3 || b0 == 0xC4 || b0 == 0xC5) && b1 >= 0x80 && b1 <= 0xBF)
                    {
                        errors.Add(string.Format("{0}[{1}] ({2}): olasi UTF-8 kacagi", fname, i, a[i].Key));
                        break;
                    }
                }
                if (sb.Contains("\"}")) errors.Add(string.Format("{0}[{1}]: deger icinde \"}}", fname, i));
                if (a[i].Key == "LOC_LANGUAGE_SOUND" && sb != "loc\\eng\\") errors.Add("LOC_LANGUAGE_SOUND bozulmus!");
                if (a[i].Key == "null_txt_xzy" && sb != "null_txt") errors.Add("null_txt_xzy bozulmus!");
            }
        }

        byte[] trBytes = new byte[] { 0xC7, 0xE7, 0xD0, 0xF0, 0xDD, 0xFD, 0xD6, 0xF6, 0xDE, 0xFE, 0xDC, 0xFC };
        string[] fontFiles = Directory.GetFiles(monoDir);
        int fontOk = 0;
        foreach (string ff in fontFiles)
        {
            if (!ff.EndsWith(".bp8", StringComparison.OrdinalIgnoreCase)) continue;
            string fname = Path.GetFileName(ff);
            int blks;
            byte[] tgaRaw = DecodeBp8(File.ReadAllBytes(ff), out blks);
            TgaImage tga = DecodeTga(tgaRaw);
            MonoFontData pf = ParseMonoFont(tga);
            if (pf.Glyphs.Count != 224) { errors.Add(fname + ": glif sayisi != 224"); continue; }
            foreach (byte tb in trBytes)
            {
                GlyphInfo g = pf.Glyphs[tb - 0x20];
                bool ink = false;
                for (int dy = 1; dy < pf.RowH && !ink; dy++)
                    for (int dx = 0; dx < g.Width; dx++)
                        if (tga.Pixels[((g.RowY + dy) * tga.W + g.X0 + dx) * 3] >= 16) { ink = true; break; }
                if (!ink) errors.Add(string.Format("{0}: Turkce glif 0x{1:X2} bos!", fname, tb));
            }
            fontOk++;
        }

        if (errors.Count > 0)
        {
            string msg = "Dogrulama hatalari:\n  - " + string.Join("\n  - ", errors.ToArray());
            throw new InvalidOperationException(msg);
        }
        Console.WriteLine(string.Format("  OK: {0} metin girdisi ve {1} font basariyla dogrulandi!", totalChecked, fontOk));
    }

    public static void Install(string gameDir, string patchJsonPath)
    {
        EnsureBackup(gameDir);
        PatchAllFonts(gameDir);
        ApplyAllTexts(gameDir, patchJsonPath);
        Validate(gameDir);
    }

    public static void Restore(string gameDir)
    {
        string bkLoc = Path.Combine(gameDir, "TurkishMod_Backup", "Loc", "Eng");
        string bkMono = Path.Combine(gameDir, "TurkishMod_Backup", "MonoFont");
        if (!Directory.Exists(bkLoc) || !File.Exists(Path.Combine(bkLoc, "Frontend.txt")))
            throw new DirectoryNotFoundException("Yedek klasoru bulunamadi: " + bkLoc);
        if (!Directory.Exists(bkMono))
            throw new DirectoryNotFoundException("Font yedek klasoru bulunamadi: " + bkMono);

        Console.WriteLine("[1/2] Orijinal Ingilizce metinler geri yukleniyor...");
        string dstLoc = Path.Combine(gameDir, "Loc", "Eng");
        foreach (string sp in Directory.GetFiles(bkLoc))
            File.Copy(sp, Path.Combine(dstLoc, Path.GetFileName(sp)), true);

        Console.WriteLine("[2/2] Orijinal fontlar geri yukleniyor...");
        string dstMono = Path.Combine(gameDir, "MonoFont");
        foreach (string sp in Directory.GetFiles(bkMono))
            if (sp.EndsWith(".bp8", StringComparison.OrdinalIgnoreCase))
                File.Copy(sp, Path.Combine(dstMono, Path.GetFileName(sp)), true);

        File.WriteAllText(Path.Combine(gameDir, "lang.cfg"), "0\r\n", Encoding.ASCII);
        Console.WriteLine("  OK: Orijinal Ingilizce dosyalar geri yuklendi.");
    }
}
'@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies System.Web.Extensions

if ([string]::IsNullOrWhiteSpace($GameDir)) {
    $GameDir = Prompt-GameDirectory
} else {
    $GameDir = $GameDir.Trim('"').TrimEnd('\')
}

if (-not (Test-Path (Join-Path $GameDir 'ShogunM.exe'))) {
    throw "Belirtilen klasorde ShogunM.exe bulunamadi: $GameDir"
}

switch ($Mode) {
    'install' {
        [ShogunTrPatcher]::Install($GameDir, $PatchJsonPath)
    }
    'restore' {
        [ShogunTrPatcher]::Restore($GameDir)
    }
    'validate' {
        [ShogunTrPatcher]::Validate($GameDir)
    }
}
