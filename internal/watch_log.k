namespace watch_log;
import std;
import os;
import .watch_crc;
struct Row { revision: i64, key: i64, value: i64, end: i64, deleted: bool }
struct Recovery { latest: i64 = 0, valid: i64 = 0, torn: bool = false }
fn batch_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid input"; } if rc == 2 { return "corrupt batch"; }
    if rc == 3 { return "stale revision"; } if rc == 4 { return "truncated tail"; } if rc == 5 { return "batch or log limit"; }
    if rc == 6 { return "duplicate key"; } return "file operation failed";
}
fn word(data: u8[>..]&, n: i64) { for i in 4 { data.push((n >> (24 - 8 * i)) as! u8); } }
fn add_op(ops: u8[>..]&, key: const u8[:], value: const u8[:], deleted: bool) -> i64 {
    if key.len < 1 || key.len > 4096 || (deleted && value.len != 0) { return 1; }
    if value.len > 1048576 || ops.len + 9 + key.len + value.len > 4194304 { return 5; }
    word(ops, key.len); word(ops, value.len); ops.push(if deleted { 1 } else { 0 }); ops.append(key); ops.append(value); return 0;
}
fn parse_ops(log: const u8[:], start: i64, end: i64, rev: i64, rows: Row[>..]&) -> i64 {
    let first = rows.len; var pos = start;
    if start < 0 || end > log.len || start >= end { return 1; }
    while pos < end {
        if end - pos < 9 { return 1; }
        let key = pos + 9; let value = key + watch_crc::read32(log, pos); let stop = value + watch_crc::read32(log, pos + 4);
        if value <= key || value - key > 4096 || stop - value > 1048576 || stop > end || log[pos + 8] > 1 || (log[pos + 8] == 1 && stop != value) { return 1; }
        if rows.len - first >= 256 || rows.len >= 65536 { return 5; }
        for i in first..rows.len { let r = rows[i]; if log[r.key..r.value] == log[key..value] { return 6; } }
        rows.push(Row { rev, key, value, stop, log[pos + 8] == 1 }); pos = stop;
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
        if h[4] >= 128 || !watch_crc::verify(h[..16], watch_crc::read32(h, 16)) { return 2; }
        var rev = 0; for i in 8 { rev = (rev << 8) | h[4 + i]; }
        let n = watch_crc::read32(h, 12);
        if rev <= latest || n < 10 || n > 4194304 { return 2; }
        let end = pos + 20 + n; if end + 4 > log.len { break; }
        if !watch_crc::verify(log[pos..end], watch_crc::read32(log, end)) { return 2; }
        let code = parse_ops(log, pos + 20, end, rev, draft); if code != 0 { return 2; }
        pos = end + 4; latest = rev;
    }
    rows.clear(); for r in draft { rows.push(r); } state = Recovery { latest, pos, pos != log.len }; return 0;
}
fn commit_batch(log: u8[>..]&, expected: i64, rev: i64, ops: const u8[:]) -> i64 {
    if expected < 0 || rev <= expected || ops.len == 0 { return 1; }
    if ops.len > 4194304 || log.len + 24 + ops.len > 16777216 { return 5; }
    var state = Recovery { .. }; var rows: Row[>..] = [];
    let rc = replay(log, rows, state); if rc != 0 { return rc; }
    if state.torn { return 4; } if state.latest != expected { return 3; }
    let count = rows.len; rows.clear(); let code = parse_ops(ops, 0, ops.len, rev, rows); if code != 0 { return code; }
    if count + rows.len > 65536 { return 5; }
    var frame = str("KB01"); word(frame, rev >> 32); word(frame, rev); word(frame, ops.len);
    let head = watch_crc::checksum(frame); word(frame, head); frame.append(ops);
    let crc = watch_crc::checksum(frame); word(frame, crc); log.append(frame); return 0;
}
fn commit_file(path: const u8[:], log: u8[>..]&, expected: i64, rev: i64, ops: const u8[:]) -> i64 {
    var draft = str(log); let code = commit_batch(draft, expected, rev, ops); if code != 0 { return code; }
    if !write_file_atomic(path, draft) { return 7; } log.clear(); log.append(draft); return 0;
}
// Resolve the latest row per key in [lower,upper). Empty upper means unbounded.
fn range_at(log: const u8[:], at: i64, lower: const u8[:], upper: const u8[:], out: Row[>..]&) -> i64 {
    if at < 0 || (upper.len > 0 && compare(lower, upper) >= 0) { return 1; }
    var state = Recovery { .. }; var rows: Row[>..] = []; let code = replay(log, rows, state); if code != 0 { return code; }
    if state.torn { return 4; }
    var seen:   i64[>..] = []; let cap = rows.len * 2 + 1; seen.resize(cap, -1);
    var result: Row[>..] = [];
    for j in rows.len {
        let i = rows.len - 1 - j; let r = rows[i]; if r.revision > at { continue; }
        let key = log[r.key..r.value];
        if compare(key, lower) < 0 || (upper.len != 0 && compare(key, upper) >= 0) { continue; }
        var slot = watch_crc::checksum(key) % cap;
        while seen[slot] >= 0 {
            let x = rows[seen[slot]]; if log[x.key..x.value] == key { break; } slot = (slot + 1) % cap;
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
        result.clear(); for item in scratch { result.push(item); } width *= 2;
    }
    out.clear(); for r in result { out.push(r); } return 0;
}
