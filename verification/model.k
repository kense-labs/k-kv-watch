import std;
import kv_watch from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var k = 0; let keys = ["a/1", "b/2", "a/3"]; let prefixes = ["", "a/", "b/", "c"];
    var log = str("");
    for rev in 1..4 {
        var ops = str("");
        for i in 3 { if i == rev - 1 { continue; } assert(watch_log::add_op(ops, keys[i], "", rev == 3) == 0); }
        assert(watch_log::commit_batch(log, rev - 1, rev, ops) == 0);
    }
    for id in 4 { for start in 4 { for limit in 4 { for mode in 4 {
        var c = kv_watch::Cursor { .. }; assert(kv_watch::resume(log, prefixes[id], start, c) == 0);
        if mode == 1 { c.sum ^= 1; } if mode == 2 { c.offset += 1; }
        let saved = c; var out: kv_watch::Change[>..] = [kv_watch::Change { 0, 0, 0, false }];
        let input = if mode == 3 { log[..log.len - 1] } else { log[..] };
        let rc = kv_watch::next_change(input, c, limit, out);
        var target = start + 1; if id == 2 && target == 2 { target = 3; }
        let count = if id == 0 || (id == 1 && target == 2) { 2 } else { 1 };
        let want = if limit == 0 { 1 } else if mode == 3 { 4 } else if mode != 0 { 9 } else if target > 3 || id == 3 { 8 } else if count > limit { 10 } else { 0 };
        var post = c.revision == start && c.sum == saved.sum && c.offset == saved.offset && out.len == 1 && out[0].key == 0;
        if want == 0 {
            post = c.revision == target && out.len == count && c.offset > saved.offset;
            var j = 0; for x in 3 {
                if x == target - 1 || (id == 1 && x == 1) || (id == 2 && x != 1) { continue; }
                post = post && j < out.len && log[out[j].key..out[j].value] == keys[x] && out[j].deleted == (target == 3); j += 1;
            }
        }
        law(k, want == 0, rc == 0, rc == want && post); k += 1;
    } } } }
}
