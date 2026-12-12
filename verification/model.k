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
