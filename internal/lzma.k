namespace lzma;
import std;
struct Decoder { range: i64 = 4294967295, code: i64 = 0, pos: i64 = 0, bad: bool = false, state: i64 = 0, rep: i64[4] = [1; 4], lc: i64 = 0, lp: i64 = 0, pb: i64 = 0, prob: i64[14148] = [1024; 14148] }
inline fn normalize(s: const u8[:], d: Decoder&) {
    if d.range < 16777216 {
        if d.pos >= s.len { d.bad = true; return; }
        d.range <<= 8; d.code = (d.code << 8) | s[d.pos]; d.pos += 1;
    }
}
inline fn bit(s: const u8[:], d: Decoder&, index: i64) -> i64 {
    normalize(s, d); let pr = d.prob[index]; let bound = (d.range >> 11) * pr;
    if d.code < bound { d.range = bound; d.prob[index] += ((2048 - pr) >> 5); return 0; }
    d.range -= bound; d.code -= bound; d.prob[index] -= pr >> 5; return 1;
}
inline fn tree(s: const u8[:], d: Decoder&, base: i64, n: i64, reverse: bool) -> i64 {
    var x = 1; var value = 0; for j in n { let b = bit(s, d, base + x); x = 2 * x + b; value |= b << j; }
    return if reverse { value } else { x - (1 << n) };
}
fn length(s: const u8[:], d: Decoder&, base: i64, ps: i64) -> i64 {
    if bit(s, d, base) == 0 { return 2 + tree(s, d, base + 2 + 8 * ps, 3, false); }
    if bit(s, d, base + 1) == 0 { return 10 + tree(s, d, base + 130 + 8 * ps, 3, false); }
    return 18 + tree(s, d, base + 258, 8, false);
}
inline fn distance(s: const u8[:], d: Decoder&, n: i64) -> i64 {
    let slot = tree(s, d, 1460 + 64 * min(n - 2, 3), 6, false); if slot < 4 { return slot + 1; }
    let bits = (slot >> 1) - 1; var v = 2 + (slot & 1);
    if slot < 14 { v <<= bits; return v + 1 + tree(s, d, 1716 + v - slot - 1, bits, true); }
    for j in 0..(bits - 4) {
        normalize(s, d); d.range >>= 1; v <<= 1;
        if d.code >= d.range { d.code -= d.range; v += 1; }
    }
    return (v << 4) + 1 + tree(s, d, 1844, 4, true);
}
fn literal(s: const u8[:], d: Decoder&, out: u8[>..]&, pos: i64) -> bool {
    let prev = if pos == 0 { 0 } else { out[out.len - 1] as i64 };
    let base = 1860 + 768 * (((pos & d.lp) << d.lc) + (prev >> (8 - d.lc)));
    var matched = d.state >= 7; var refbyte = 0;
    if matched { if d.rep[0] > pos { return false; } refbyte = out[out.len - d.rep[0]]; }
    var x = 1; for j in 8 {
        let expected = (refbyte >> (7 - j)) & 1;
        let index = if matched { base + 256 + 256 * expected + x } else { base + x };
        let b = bit(s, d, index); if b != expected { matched = false; } x = 2 * x + b;
    }
    out.push((x - 256) as u8);
    if d.state < 4 { d.state = 0; } else if d.state < 10 { d.state -= 3; } else { d.state -= 6; } return true;
}
fn chunk(s: const u8[:], d: Decoder&, out: u8[>..]&, first: i64, size: i64, window: i64) -> bool {
    if s.len < 5 || s[0] != 0 { return false; }
    d.pos = 5; d.range = 4294967295; d.code = 0; for i in 1..5 { d.code = (d.code << 8) | s[i]; }
    if d.code == d.range { return false; }
    let target = out.len + size;
    while out.len < target {
        if d.bad { return false; } let pos = out.len - first; let ps = pos & d.pb; let state = d.state;
        if bit(s, d, state * 16 + ps) == 0 { if !literal(s, d, out, pos) { return false; } continue; }
        var n = 0;
        if bit(s, d, 192 + state) == 0 {
            n = length(s, d, 432, ps); d.rep[3] = d.rep[2]; d.rep[2] = d.rep[1]; d.rep[1] = d.rep[0]; d.rep[0] = distance(s, d, n); d.state = if state < 7 { 7 } else { 10 };
        } else {
            if bit(s, d, 204 + state) == 0 {
                if bit(s, d, 240 + state * 16 + ps) == 0 { n = 1; d.state = if state < 7 { 9 } else { 11 }; }
            } else {
                var j = 1; if bit(s, d, 216 + state) != 0 { j = 2 + bit(s, d, 228 + state); }
                let r = d.rep[j]; while j > 0 { d.rep[j] = d.rep[j - 1]; j -= 1; } d.rep[0] = r;
            }
            if n == 0 { n = length(s, d, 946, ps); d.state = if state < 7 { 8 } else { 11 }; }
        }
        let r = d.rep[0]; if r > pos || r > window || n > target - out.len { return false; }
        for j in n { let c = out[out.len - r]; out.push(c); }
    }
    normalize(s, d); return !d.bad && d.pos == s.len && d.code == 0;
}
fn decode(s: const u8[:], p: i64&, window: i64, limit: i64, out: u8[>..]&) -> i64 {
    var d = Decoder { .. }; var first = -1; var props = false; var reset = true;
    while p < s.len {
        let tag = s[p] as i64; p += 1; if tag == 0 { return 0; }
        if tag == 1 || tag >= 224 { first = out.len; props = false; } if first < 0 || s.len - p < 2 { return 3; }
        let size = 1 + 256 * (s[p] as i64) + s[p + 1]; p += 2;
        if tag == 1 || tag == 2 {
            if size > s.len - p { return 3; } if size > limit - out.len { return 2; }
            out.append(s[p..p + size]); p += size; reset = true; continue;
        }
        if tag < 128 || s.len - p < 2 { return 3; }
        let n = size + ((tag & 31) << 16); let packed = 1 + 256 * (s[p] as i64) + s[p + 1]; p += 2;
        if tag >= 192 {
            if p == s.len { return 3; } let b = s[p] as i64; p += 1;
            let lc = b % 9; let lp = (b / 9) % 5; let pb = b / 45; if lc + lp > 4 || pb > 4 { return 3; }
            d.lc = lc; d.lp = (1 << lp) - 1; d.pb = (1 << pb) - 1; props = true;
        }
        if !props || (reset && tag < 160) { return 3; }
        if tag >= 160 { d.state = 0; d.rep = [1; 4]; for j in d.prob.len { d.prob[j] = 1024; } reset = false; }
        if packed > s.len - p { return 3; } if n > limit - out.len { return 2; }
        if !chunk(s[p..p + packed], d, out, first, n, window) { return 3; } p += packed;
    }
    return 3;
}
