namespace archive_xz;
import std;
import .internal.lzma;
import .internal.digest_crc;
import .internal.digest_sha2;
struct Block { stream: i64, start: i64, unpadded: i64, first: i64, after: i64, check: i64, window: i64 }
inline fn xz_diagnostic(rc: i64) -> const u8[:] { if rc == 0 { return "ok"; } if rc == 1 { return "invalid stream header"; } if rc == 2 { return "output limit"; } if rc == 3 { return "invalid LZMA2"; } if rc == 4 { return "checksum mismatch"; } if rc == 5 { return "invalid block header or padding"; } if rc == 6 { return "size mismatch"; } if rc == 7 { return "invalid index or footer"; } if rc == 8 { return "unsupported filter or check"; } if rc == 9 { return "unsafe path"; } return "block limit"; }
inline fn little(s: const u8[:], p: i64) -> i64 { var v = 0; for i in 4 { v |= (s[p + i] as i64) << (8 * i); } return v; }
inline fn crc(s: const u8[:], first: i64, stop: i64) -> bool { return little(s, stop) == digest_crc::checksum(s[first..stop]); }
fn check_data(s: const u8[:], p: i64, kind: i64, data: const u8[:]) -> bool {
    if kind == 0 { return true; }
    if kind == 1 { return little(s, p) == digest_crc::checksum(data); }
    if kind == 4 {
        var state: u64 = 0xffffffffffffffff;
        for c in data { state ^= c; for j in 8 { if (state & 1) == 1 { state = (state >> 1) ^ 0xc96c5795d7870f42; } else { state >>= 1; } } }
        state ^= 0xffffffffffffffff;
        for i in 8 { if s[p + i] != ((state >> (8 * i)) & 255) { return false; } } return true;
    }
    let hash = digest_sha2::sha256(data); return hash[..] == s[p..p + 32];
}
inline fn vli(s: const u8[:], p: i64&, end: i64) -> i64 {
    var value = 0; for i in 9 { if p >= end { return -1; } let b = s[p] as i64; p += 1;
        if i > 0 && b == 0 { return -1; } value |= (b & 127) << (7 * i); if b < 128 { return value; } }
    return -1;
}
inline fn padding(s: const u8[:], p: i64&) -> bool { while p % 4 != 0 { if p >= s.len || s[p] != 0 { return false; } p += 1; } return true; }
fn unpack(s: const u8[:], p: i64&, kind: i64, limit: i64, buf: u8[>..]&, window: i64&, unpadded: i64&) -> i64 {
    let start = p; let header = ((s[p] as i64) + 1) * 4; if header > s.len - p { return 5; }
    let end = p + header - 4; if !crc(s, p, end) { return 4; }
    let flags = s[p + 1]; if (flags & 60) != 0 { return 5; } p += 2;
    var packed = -1; var expected = -1;
    if (flags & 64) != 0 { packed = vli(s, p, end); if packed < 1 { return 5; } }
    if (flags & 128) != 0 { expected = vli(s, p, end); if expected < 0 { return 5; } if expected > limit { return 2; } }
    let count = (flags & 3) as i64; var deltas: i64[3] = [0; 3];
    for i in 0..count + 1 {
        let id = vli(s, p, end); let n = vli(s, p, end); if id < 0 || n < 0 || n > end - p { return 5; }
        if n != 1 { return 8; } let prop = s[p] as i64; p += 1;
        if i == count {
            if id != 33 { return 8; } if prop > 40 { return 5; }
            window = if prop == 40 { 4294967295 } else { (2 + (prop & 1)) << (11 + (prop >> 1)) };
        } else { if id != 3 { return 8; } deltas[count - 1 - i] = prop + 1; }
    }
    while p < end { if s[p] != 0 { return 5; } p += 1; } p = end + 4;
    let body = p; let rc = lzma::decode(s, p, window, limit, buf); if rc != 0 { return rc; }
    if (packed >= 0 && packed != p - body) || (expected >= 0 && expected != buf.len) { return 6; }
    for j in count { let distance = deltas[j]; if distance < buf.len { for i in distance..buf.len { buf[i] += buf[i - distance]; } } }
    let width = if kind == 0 { 0 } else if kind == 1 { 4 } else if kind == 4 { 8 } else { 32 };
    unpadded = p - start + width;
    if !padding(s, p) { return 5; } if width > s.len - p || !check_data(s, p, kind, buf) { return 4; } p += width; return 0;
}
fn index_footer(s: const u8[:], p: i64&, kind: i64, blocks: const Block[:]) -> bool {
    let first = p; p += 1; if vli(s, p, s.len) != blocks.len { return false; }
    for b in blocks { if vli(s, p, s.len) != b.unpadded || vli(s, p, s.len) != b.after - b.first { return false; } }
    if !padding(s, p) || s.len - p < 16 || !crc(s, first, p) { return false; }
    let backward = (p - first) / 4; p += 4;
    if little(s, p) != digest_crc::checksum(s[p + 4..p + 10]) { return false; }
    if little(s, p + 4) != backward || s[p + 8] != 0 || s[p + 9] != kind || s[p + 10..p + 12] != "YZ" { return false; }
    p += 12; return true;
}
fn decompress_file(s: const u8[:], limit: i64, max_blocks: i64, out: u8[>..]&, blocks: Block[>..]&, p: i64&) -> i64 {
    p = 0; if limit < 0 { return 2; } if s.len == 0 { return 1; }
    var pending: Block[>..] = []; var all = str(""); var buf = str(""); var stream = 0;
    while p < s.len {
        if s.len - p < 12 || s[p..p + 6] != "\xfd7zXZ\x00" || s[p + 6] != 0 { return 1; }
        let kind = s[p + 7] as i64; if kind != 0 && kind != 1 && kind != 4 && kind != 10 { return 8; }
        if !crc(s, p + 6, p + 8) { return 4; } p += 12; let first = pending.len;
        while p < s.len && s[p] != 0 {
            if pending.len >= max_blocks { return 10; } buf.clear(); let start = p; var window = 0; var unpadded = 0;
            let rc = unpack(s, p, kind, limit - all.len, buf, window, unpadded); if rc != 0 { return rc; }
            let pos = out.len + all.len; all.append(buf);
            pending.push(Block { stream: stream, start: start, unpadded: unpadded, first: pos, after: pos + buf.len, check: kind, window: window });
        }
        if p == s.len || !index_footer(s, p, kind, pending[first..]) { return 7; }
        stream += 1; while p < s.len && s[p] == 0 { p += 1; } if p % 4 != 0 { return 7; }
    }
    out.append(all); blocks.append(pending); return 0;
}
fn decompress_named(name: const u8[:], s: const u8[:], limit: i64, max_blocks: i64, out: u8[>..]&, blocks: Block[>..]&, p: i64&) -> i64 {
    p = 0; if name.len == 0 { return 9; }
    var seg = 0;
    for i in name.len {
        let c = name[i];
        if c == 0 || c == 92 || c == 58 { return 9; }
        if c == 47 {
            if seg == 0 || (seg == 1 && name[i - 1] == 46) || (seg == 2 && name[i - 2] == 46 && name[i - 1] == 46) { return 9; }
            seg = 0;
        } else { seg += 1; }
    }
    if seg == 0 || (seg == 1 && name[name.len - 1] == 46) || (seg == 2 && name[name.len - 2] == 46 && name[name.len - 1] == 46) { return 9; }
    return decompress_file(s, limit, max_blocks, out, blocks, p);
}
inline fn is_xz(s: const u8[:]) -> bool {
    return s.len >= 6 && s[0] == 253 && s[1] == 55 && s[2] == 122 && s[3] == 88 && s[4] == 90 && s[5] == 0;
}
fn decompress(s: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    var blocks: Block[>..] = []; var p = 0;
    return decompress_file(s, limit, 1024, out, blocks, p);
}
inline fn push_le32(out: u8[>..]&, v: u32) {
    out.push((v & 255) as! u8); out.push(((v >> 8) & 255) as! u8);
    out.push(((v >> 16) & 255) as! u8); out.push(((v >> 24) & 255) as! u8);
}
inline fn push_vli(out: u8[>..]&, val: i64) {
    var v = val;
    while v >= 128 { out.push(((v & 127) | 128) as! u8); v >>= 7; }
    out.push(v as! u8);
}
fn compress_uncompressed(data: const u8[:], out: u8[>..]&) -> i64 {
    out.clear();
    // Stream header: magic(6) + flags(0x00, 0x01 = CRC32) + CRC32(flags)
    out.append("\xfd\x37\x7a\x58\x5a\x00\x00\x01");
    push_le32(out, digest_crc::checksum(out[6..8]));
    var unpadded: i64 = 0;
    if data.len > 0 {
        let blk_start = out.len;
        // Block header (12 bytes): size_enc=2 (12 bytes), flags=0x00 (1 filter), id=0x21 (LZMA2), props_len=1, prop=0x00 (4 KiB dict), 2 pad bytes, CRC32
        out.append("\x02\x00\x21\x01\x00\x00\x00\x00");
        push_le32(out, digest_crc::checksum(out[blk_start..blk_start + 8]));
        var pos: i64 = 0;
        var first = true;
        while pos < data.len {
            let chunk = min(data.len - pos, 65536);
            out.push(if first { 1 as u8 } else { 2 as u8 });
            let n1 = chunk - 1;
            out.push(((n1 >> 8) & 255) as! u8);
            out.push((n1 & 255) as! u8);
            out.append(data[pos..pos + chunk]);
            pos += chunk;
            first = false;
        }
        out.push(0); // LZMA2 end marker
        unpadded = (out.len - blk_start) + 4;
        while out.len % 4 != 0 { out.push(0); }
        push_le32(out, digest_crc::checksum(data));
    }
    // Index
    let idx_start = out.len;
    out.push(0); // index indicator
    if data.len > 0 {
        push_vli(out, 1);
        push_vli(out, unpadded);
        push_vli(out, data.len);
    } else {
        push_vli(out, 0);
    }
    while out.len % 4 != 0 { out.push(0); }
    let idx_crc = digest_crc::checksum(out[idx_start..out.len]);
    push_le32(out, idx_crc);
    let backward = ((out.len - idx_start) / 4 - 1) as u32;
    // Stream footer: CRC32(backward + flags) + backward(4) + flags(0x00, 0x01) + "YZ"
    var ftr: u8[6] = [
        (backward & 255) as! u8,
        ((backward >> 8) & 255) as! u8,
        ((backward >> 16) & 255) as! u8,
        ((backward >> 24) & 255) as! u8,
        0, 1
    ];
    push_le32(out, digest_crc::checksum(ftr[..]));
    out.append(ftr[..]);
    out.append("YZ");
    return 0;
}
