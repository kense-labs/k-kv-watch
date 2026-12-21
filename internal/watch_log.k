namespace watch_log;
import std;
import os;
import .watch_crc;
struct Row { revision: i64, key: i64, value: i64, end: i64, deleted: bool }
struct Recovery { latest: i64 = 0, valid: i64 = 0, torn: bool = false }
inline fn batch_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid input"; } if rc == 2 { return "corrupt batch"; }
    if rc == 3 { return "stale revision"; } if rc == 4 { return "truncated tail"; } if rc == 5 { return "batch or log limit"; }
    if rc == 6 { return "duplicate key"; } return "file operation failed";
}
inline fn word(data: u8[>..]&, n: i64) {
    let b: u8[4] = [(n >> 24) as! u8, (n >> 16) as! u8, (n >> 8) as! u8, n as! u8];
    data.append(b);
}
inline fn put32(dst: u8[:], at: i64, n: i64) {
    let w = dst[at..at + 4];
    w[0] = (n >> 24) as! u8; w[1] = (n >> 16) as! u8; w[2] = (n >> 8) as! u8; w[3] = n as! u8;
}
inline fn add_op(ops: u8[>..]&, key: const u8[:], value: const u8[:], deleted: bool) -> i64 {
    if key.len < 1 || key.len > 4096 || (deleted && value.len != 0) { return 1; }
    if value.len > 1048576 || ops.len + 9 + key.len + value.len > 4194304 { return 5; }
    let kl = key.len; let vl = value.len;
    let hdr: u8[9] = [(kl >> 24) as! u8, (kl >> 16) as! u8, (kl >> 8) as! u8, kl as! u8, (vl >> 24) as! u8, (vl >> 16) as! u8, (vl >> 8) as! u8, vl as! u8, if deleted { 1 } else { 0 }];
    ops.append(hdr); ops.append(key); ops.append(value); return 0;
}
fn parse_ops(log: const u8[:], start: i64, end: i64, rev: i64, rows: Row[>..]&) -> i64 {
    let first = rows.len; var pos = start;
    if start < 0 || end > log.len || start >= end { return 1; }
    while pos < end {
        if end - pos < 9 { return 1; }
        let oh = log[pos..pos + 9];
        let klen = (((oh[0] as u32) << 24) | ((oh[1] as u32) << 16) | ((oh[2] as u32) << 8) | (oh[3] as u32)) as i64;
        let vlen = (((oh[4] as u32) << 24) | ((oh[5] as u32) << 16) | ((oh[6] as u32) << 8) | (oh[7] as u32)) as i64;
        let del = oh[8];
        let key = pos + 9; let value = key + klen; let stop = value + vlen;
        if klen <= 0 || klen > 4096 || vlen > 1048576 || stop > end || del > 1 || (del == 1 && vlen != 0) { return 1; }
        if rows.len - first >= 256 || rows.len >= 65536 { return 5; }
        let kslice = log[key..value];
        for i in first..rows.len { let r = rows[i]; if r.value - r.key == klen && log[r.key..r.value] == kslice { return 6; } }
        rows.push(Row { rev, key, value, stop, del == 1 }); pos = stop;
    }
    return 0;
}
// KB01 | revision(8) | payload length(4) | header CRC(4) | operations | frame CRC(4).
// Offsets are borrowed from the immutable log. Only complete frames enter the index.
fn replay(log: const u8[:], rows: Row[>..]&, state: Recovery&) -> i64 {
    if log.len > 16777216 { return 5; }
    var draft: Row[>..] = []; var pos = 0; var latest = 0;
    while pos < log.len {
        let h = log[pos..]; let magic = "KB01"; for i in 4 { if i < h.len && h[i] != magic[i] { return 2; } }
        if h.len < 20 { break; }
        let hdr = h[..20];
        if hdr[4] >= 128 || !watch_crc::verify(hdr[..16], watch_crc::read32(hdr, 16)) { return 2; }
        let rev = ((hdr[4] as i64) << 56) | ((hdr[5] as i64) << 48) | ((hdr[6] as i64) << 40) | ((hdr[7] as i64) << 32) | ((hdr[8] as i64) << 24) | ((hdr[9] as i64) << 16) | ((hdr[10] as i64) << 8) | (hdr[11] as i64);
        let n = watch_crc::read32(hdr, 12) as i64;
        if rev <= latest || n < 10 || n > 4194304 { return 2; }
        let end = pos + 20 + n; if end + 4 > log.len { break; }
        if !watch_crc::verify(log[pos..end], watch_crc::read32(log, end)) { return 2; }
        let code = parse_ops(log, pos + 20, end, rev, draft); if code != 0 { return 2; }
        pos = end + 4; latest = rev;
    }
    rows.clear(); for r in draft { rows.push(r); } state = Recovery { latest, pos, pos != log.len }; return 0;
}
inline fn append_frame(log: u8[>..]&, existing_rows: i64, rev: i64, ops: const u8[:]) -> i64 {
    if ops.len == 0 { return 1; }
    if ops.len > 4194304 || log.len + 24 + ops.len > 16777216 { return 5; }
    var parsed: Row[>..] = []; let code = parse_ops(ops, 0, ops.len, rev, parsed); if code != 0 { return code; }
    if existing_rows + parsed.len > 65536 { return 5; }
    var hdr: u8[20] = [0; 20];
    hdr[0] = 'K'; hdr[1] = 'B'; hdr[2] = '0'; hdr[3] = '1';
    put32(hdr, 4, rev >> 32); put32(hdr, 8, rev); put32(hdr, 12, ops.len);
    let head = watch_crc::checksum(hdr[..16]); put32(hdr, 16, head as i64);
    let c1 = watch_crc::update(head, hdr[16..20]);
    let crc = watch_crc::update(c1, ops);
    let tail: u8[4] = [(crc >> 24) as! u8, (crc >> 16) as! u8, (crc >> 8) as! u8, crc as! u8];
    log.append(hdr); log.append(ops); log.append(tail); return 0;
}
fn commit_batch(log: u8[>..]&, expected: i64, rev: i64, ops: const u8[:]) -> i64 {
    if expected < 0 || rev <= expected || ops.len == 0 { return 1; }
    if ops.len > 4194304 || log.len + 24 + ops.len > 16777216 { return 5; }
    var state = Recovery { .. }; var rows: Row[>..] = [];
    let rc = replay(log, rows, state); if rc != 0 { return rc; }
    if state.torn { return 4; } if state.latest != expected { return 3; }
    return append_frame(log, rows.len, rev, ops);
}
fn commit_file(path: const u8[:], log: u8[>..]&, expected: i64, rev: i64, ops: const u8[:]) -> i64 {
    var draft = str(log); let code = commit_batch(draft, expected, rev, ops); if code != 0 { return code; }
    if !write_file_atomic(path, draft) { return 7; } log.clear(); log.append(draft); return 0;
}
fn range_rows(log: const u8[:], rows: const Row[:], at: i64, lower: const u8[:], upper: const u8[:], out: Row[>..]&) {
    var cap = 8; let need = rows.len * 2 + 1; while cap < need { cap <<= 1; }
    let mask = cap - 1;
    var seen:   i64[>..] = []; seen.resize(cap, -1);
    var result: Row[>..] = [];
    let has_upper = upper.len != 0;
    for j in rows.len {
        let i = rows.len - 1 - j; let r = rows[i]; if r.revision > at { continue; }
        let key = log[r.key..r.value];
        if compare(key, lower) < 0 || (has_upper && compare(key, upper) >= 0) { continue; }
        var slot = (watch_crc::checksum(key) as i64) & mask;
        while seen[slot] >= 0 {
            let x = rows[seen[slot]]; if x.value - x.key == key.len && log[x.key..x.value] == key { break; } slot = (slot + 1) & mask;
        }
        if seen[slot] >= 0 { continue; } seen[slot] = i;
        if !r.deleted { result.push(r); }
    }
    var width = 1; var scratch: Row[>..] = [];
    while width < result.len {
        scratch.clear(); var base = 0;
        while base < result.len {
            let mid = min(base + width, result.len); let end = min(mid + width, result.len);
            var a = base; var b = mid;
            while a < mid || b < end {
                if b == end || (a < mid && compare(log[result[a].key..result[a].value], log[result[b].key..result[b].value]) < 0) { scratch.push(result[a]); a += 1; }
                else { scratch.push(result[b]); b += 1; }
            }
            base = end;
        }
        result.clear(); for item in scratch { result.push(item); } width <<= 1;
    }
    out.clear(); for r in result { out.push(r); }
}
// Resolve the latest row per key in [lower,upper). Empty upper means unbounded.
fn range_at(log: const u8[:], at: i64, lower: const u8[:], upper: const u8[:], out: Row[>..]&) -> i64 {
    if at < 0 || (upper.len > 0 && compare(lower, upper) >= 0) { return 1; }
    var state = Recovery { .. }; var rows: Row[>..] = []; let code = replay(log, rows, state); if code != 0 { return code; }
    if state.torn { return 4; }
    range_rows(log, rows, at, lower, upper, out); return 0;
}
