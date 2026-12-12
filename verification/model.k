import std;
import cloud_watch from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    let events = ["ADDED", "MODIFIED", "DELETED", "BOOKMARK", "INVALID"];
    var n = 0;
    for e in 5 { for present in 2 { for same in 2 { for own in 2 { for version in 3 {
        let uid = if same == 1 { "u" } else { "v" }; let ns = if own == 1 { "ns" } else { "bad" };
        let v = if version == 0 { "first" } else { if version == 1 { "second" } else { "" } };
        let line = str("{\"type\":\"", events[e], "\",\"object\":{\"metadata\":{\"name\":\"a\",\"namespace\":\"", ns, "\",\"uid\":\"", uid, "\",\"resourceVersion\":\"", v, "\"}}}");
        var cache = cloud_watch::Snapshot { version: "old", count: present, .. };
        if present == 1 { cache.items[0] = cloud_watch::Resource { "a", "u", "first" }; }
        var change = true;
        let ok = version < 2 && (e == 3 || (own == 1 && e < 3 && (present == 0 || same == 1 || e == 0)));
        let expected = if e == 3 { present } else { if e == 2 { 0 } else { 1 } };
        let changed = if e == 3 { false } else { if e == 2 { present == 1 } else { present == 0 || same == 0 || version != 0 } };
        let rc = cloud_watch::watch_changes("ns", line, cache, change);
        var post = cache.version[..] == "old" && cache.count == present && change;
        if ok { post = cache.count == expected && change == changed && cache.version[..] == v && (e >= 2 || cache.items[0].uid[..] == uid); }
        law(n, ok, rc == 0, post); n += 1;
    } } } } }
}
