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
        law(n, ok, rc == 0, post && pagination(e, present, same, own, version)); n += 1;
    } } } } }
    for sync in 2 { for present in 2 { for event in 6 { for fault in 6 {
        streaming(n, sync, present, event, fault); n += 1;
    } } } }
}
fn list_page(rv: const u8[:], next: const u8[:], name: const u8[:], ns: const u8[:]) -> u8[>..] {
    return str("{\"apiVersion\":\"helm.cattle.io/v1\",\"kind\":\"HelmChartList\",\"metadata\":{\"resourceVersion\":\"", rv, "\",\"continue\":\"", next, "\"},\"items\":[{\"metadata\":{\"name\":\"", name, "\",\"uid\":\"u-", name, "\",\"namespace\":\"", ns, "\",\"resourceVersion\":\"opaque\"}}]}");
}
fn pagination(mode: i64, http: i64, unique: i64, own: i64, rv: i64) -> bool {
    var s = cloud_watch::Session { ns: "ns", api: "helm.cattle.io/v1", kind: "HelmChart", .. };
    var change = false;
    if cloud_watch::page(s, "", 200, list_page("old", "", "old", "ns")) != 0 { return false; }
    let expired = if http == 0 { cloud_watch::observe(s, 410, "", change) } else { cloud_watch::observe(s, 200, "{\"type\":\"ERROR\",\"object\":{\"code\":410}}", change) };
    if expired != 410 || s.watching || s.live.version[..] != "old" { return false; }
    if cloud_watch::page(s, "", 200, list_page("new", "token", "a", "ns")) != 0 || s.watching || s.live.version[..] != "old" { return false; }
    let second = list_page(if rv == 0 { "new" } else if rv == 1 { "other" } else { "" }, if mode == 1 { "third" } else if mode == 2 { "token" } else { "" }, if unique == 1 { "b" } else { "a" }, if own == 1 { "ns" } else { "foreign" });
    let code = cloud_watch::page(s, if mode == 3 { "wrong" } else { "token" }, if mode == 4 { 410 } else { 200 }, second);
    let valid = rv == 0 && own == 1 && unique == 1;
    let expected = if mode == 3 { -6 } else if mode == 4 { 410 } else if rv == 2 || mode == 2 { -1 } else if !valid { -2 } else { 0 };
    if code != expected { return false; }
    if valid && mode == 0 { return s.watching && s.live.version[..] == "new" && s.live.count == 2 && s.live.items[1].name[..] == "b" && s.pages == 0; }
    let kept = if mode == 3 { 1 } else if valid && mode == 1 { 2 } else { 0 };
    return !s.watching && s.pages == kept && s.draft.count == kept && s.live.version[..] == "old" && s.live.count == 1 && s.live.items[0].name[..] == "old";
}
fn streaming(index: i64, sync: i64, present: i64, event: i64, fault: i64) {
    let ops = ["ADDED", "MODIFIED", "DELETED", "BOOKMARK", "BOOKMARK", "INVALID"];
    let ns = if fault == 1 { "other" } else { "ns" };
    let uid = if fault == 2 { "different" } else { "u" };
    let rv = if fault == 3 { "" } else { "new" };
    let kind = if fault == 4 { "Service" } else { "EndpointSlice" };
    let api = if fault == 5 { "v1" } else { "discovery.k8s.io/v1" };
    let marker = if event == 3 { "true" } else { "false" };
    let obj = str("{\"apiVersion\":\"", api, "\",\"kind\":\"", kind, "\",\"metadata\":{\"namespace\":\"", ns, "\",\"uid\":\"", uid, "\",\"resourceVersion\":\"", rv, "\",\"name\":\"a\",\"annotations\":{\"k8s.io/initial-events-end\":\"", marker, "\"}}}");
    var w = cloud_watch::WatchList { "ns", "discovery.k8s.io/v1", "EndpointSlice", .. };
    var initial = cloud_watch::Snapshot { scope: "ns", version: "old", count: present, .. };
    if present == 1 { initial.items[0] = cloud_watch::Resource { "a", "u", "old" }; }
    w.synced = sync == 1;
    if w.synced { w.live = initial; } else { w.pending = initial; w.live.version = "stale"; }
    let valid = fault == 0 || fault == 2;
    let want = valid && ((event == 0 && present == 0) || ((event == 1 || event == 2) && sync == 1 && present == 1 && fault == 0) || (event == 3 && sync == 0) || (event == 4 && sync == 1));
    var bytes = str("x");
    let actual = cloud_watch::emit(w, ops[event], obj, bytes) == 0;
    let published = sync == 1 || (want && event == 3);
    let count = if want && event == 0 { 1 } else if want && event == 2 { 0 } else { present };
    let version = if want { "new" } else { "old" };
    var post = w.synced == published;
    if published {
        post = post && w.pending.count == 0 && w.pending.version.len == 0 && w.live.count == count && w.live.version[..] == version;
    } else {
        post = post && w.live.version[..] == "stale" && w.live.count == 0 && w.pending.count == count && w.pending.version[..] == version;
    }
    if count > 0 {
        let item = if published { w.live.items[0] } else { w.pending.items[0] };
        post = post && item.name[..] == "a" && item.uid[..] == (if want && event == 0 { uid } else { "u" }) && item.version[..] == (if want && event < 2 { "new" } else { "old" });
    }
    if want { post = post && bytes[..] == str("x{\"type\":\"", ops[event], "\",\"object\":", obj, "}\n"); } else { post = post && bytes[..] == "x"; }
    law(index, want, actual, post);
}
