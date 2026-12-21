namespace kv_watch;
import std;
import .internal.watch_log;
import .internal.watch_crc;
struct Cursor { prefix: u8[..4096] = "", revision: i64 = 0, offset: i64 = 0, sum: u32 = 0 }
struct Change { key: i64, value: i64, end: i64, deleted: bool }
inline fn watch_diagnostic(rc: i64) -> const u8[:] {
    if rc == 8 { return "no matching revision"; } if rc == 9 { return "history changed, reload snapshot"; }
    if rc == 10 { return "increase limit to receive whole revision"; } return watch_log::batch_diagnostic(rc);
}
// Bind to a known complete revision of the local log. Zero starts at the beginning.
fn resume(log: const u8[:], prefix: const u8[:], rev: i64, out: Cursor&) -> i64 {
    if prefix.len > 4096 || rev < 0 { return 1; }
    var rows: watch_log::Row[>..] = []; var state = watch_log::Recovery { .. };
    let code = watch_log::replay(log, rows, state); if code != 0 { return code; } if state.torn { return 4; }
    var offset = 0; for row in rows { if row.revision == rev { offset = row.end + 4; } }
    if rev > 0 && offset == 0 { return 9; }
    out = Cursor { prefix, rev, offset, watch_crc::checksum(log[..offset]) }; return 0;
}
// Return every matching operation from one revision in commit order.
// A copied cursor can be acknowledged only after downstream processing succeeds.
fn next_change(log: const u8[:], cursor: Cursor&, limit: i64, out: Change[>..]&) -> i64 {
    if limit < 1 || limit > 256 || cursor.revision < 0 || cursor.offset < 0 { return 1; }
    var rows: watch_log::Row[>..] = []; var state = watch_log::Recovery { .. };
    let code = watch_log::replay(log, rows, state); if code != 0 { return code; } if state.torn { return 4; }
    var anchor = 0; var rev = 0; var end = 0; var draft: Change[>..] = [];
    let pfx = cursor.prefix[..];
    for row in rows {
        if row.revision == cursor.revision { anchor = row.end + 4; }
        if row.revision <= cursor.revision { continue; }
        if rev != 0 && row.revision != rev { break; }
        if starts_with(log[row.key..row.value], pfx) {
            rev = row.revision; draft.push(Change { row.key, row.value, row.end, row.deleted });
        }
        end = row.end + 4;
    }
    if (cursor.revision > 0 && anchor == 0) || cursor.offset != anchor || cursor.sum != watch_crc::checksum(log[..anchor]) { return 9; }
    if rev == 0 { return 8; } if draft.len > limit { return 10; }
    out.clear(); for item in draft { out.push(item); }
    cursor.revision = rev; cursor.offset = end; cursor.sum = watch_crc::update(cursor.sum, log[anchor..end]); return 0;
}
