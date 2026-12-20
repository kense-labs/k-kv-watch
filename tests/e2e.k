import std;
import kv_watch from "..";
import os;
fn fixture() -> u8[>..] {
    let path = str("kv-", random_seed()); var log = str(""); var ops = str("");
    assert(watch_log::add_op(ops, "ns/b", "old", false) == 0);
    assert(watch_log::add_op(ops, "ns/a", "", false) == 0);
    assert(watch_log::add_op(ops, "ns2/x", "other", false) == 0);
    assert(watch_log::commit_file(path, log, 0, 2, ops) == 0);
    let before = str(log); ops.clear();
    assert(watch_log::add_op(ops, "ns/b", "new", false) == 0);
    assert(watch_log::add_op(ops, "ns/a", "", true) == 0);
    let valid = str(ops); assert(watch_log::add_op(ops, "ns/a", "again", false) == 0);
    assert(watch_log::commit_file(path, log, 2, 5, ops) == 6 && log[..] == before[..]);
    var disk = str(""); assert(read_file(path, disk) && disk[..] == before[..]);
    assert(watch_log::commit_file(path, log, 2, 5, valid) == 0);
    var rows: watch_log::Row[>..] = []; assert(watch_log::range_at(log, 2, "ns/", "ns0", rows) == 0 && rows.len == 2);
    assert(log[rows[0].key..rows[0].value] == "ns/a" && rows[0].end == rows[0].value && log[rows[1].value..rows[1].end] == "old");
    assert(watch_log::range_at(log, 5, "ns/", "ns0", rows) == 0 && rows.len == 1 && log[rows[0].value..rows[0].end] == "new");
    assert(watch_log::range_at(log, 5, "z", "", rows) == 0 && rows.len == 0);
    assert(write_file(path, log[..log.len - 1])); disk.clear(); assert(read_file(path, disk) && delete_file(path));
    var state = watch_log::Recovery { .. }; assert(watch_log::replay(disk, rows, state) == 0 && state.torn && state.latest == 2 && rows.len == 3 && state.valid == before.len);
    assert(watch_log::commit_batch(disk, 2, 5, valid) == 4);
    var recovered = str(disk[..state.valid]); assert(watch_log::commit_batch(recovered, 2, 5, valid) == 0 && recovered[..] == log[..]); return recovered;
}
fn main() {
    let log = fixture(); var c = kv_watch::Cursor { .. }; var items: kv_watch::Change[>..] = [];
    assert(kv_watch::resume(log, "ns/", 0, c) == 0);
    assert(kv_watch::next_change(log, c, 1, items) == 10 && c.revision == 0 && items.len == 0);
    assert(kv_watch::next_change(log, c, 2, items) == 0 && c.revision == 2 && items.len == 2 && items[1].value == items[1].end && !items[1].deleted);
    let ack = c;
    assert(kv_watch::next_change(log[..log.len - 1], c, 2, items) == 4 && c.revision == 2);
    assert(kv_watch::next_change(log, c, 2, items) == 0 && c.revision == 5 && items.len == 2 && items[1].deleted && log[items[0].value..items[0].end] == "new");
    assert(kv_watch::next_change(log, c, 2, items) == 8 && c.revision == 5 && items.len == 2);
    var other = ack; other.sum ^= 1;
    assert(kv_watch::next_change(log, other, 2, items) == 9 && other.revision == 2);
    assert(kv_watch::resume(log, "ns/", 2, other) == 0 && other.sum == ack.sum);
    assert(kv_watch::next_change(log, other, 2, items) == 0 && other.offset == c.offset);
    assert(kv_watch::resume(log, "", 3, other) == 9 && other.revision == 5);
    for rc in 11 { assert(kv_watch::watch_diagnostic(rc).len > 0); }
    assert(kv_watch::watch_diagnostic(9) == "history changed, reload snapshot"); print("E2E OK");
}
