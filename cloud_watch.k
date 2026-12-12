namespace cloud_watch;
import std;
import .internal.cloud_watch_val;
import net;
import os;
struct Resource { name: u8[..253] = "", uid: u8[..128] = "", version: u8[..255] = "" }
struct Snapshot { scope: u8[..63] = "", version: u8[..255] = "", items: Resource[64] = [Resource { .. }; 64], count: i64 = 0 }
fn watch_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 410 { return "resource expired, relist required"; } if rc > 0 { return "service refused"; }
    if rc == -6 { return "unexpected phase or continuation"; } if rc == -1 { return "invalid event or page"; } if rc == -2 { return "wrong namespace or stale identity"; } if rc == -3 { return "cache full"; } if rc == -4 { return "timeout"; } return "stream ended or failed";
}
fn token(s: const u8[:], cap: i64) -> bool {
    if s.len == 0 || s.len > cap { return false; } for c in s { if c <= 32 || c == 127 { return false; } } return true;
}
// Feed events from a single, ordered stream. Resource versions are opaque.
fn watch_changes(ns: const u8[:], line: const u8[:], state: Snapshot&, changed: bool&) -> i64 {
    if !token(ns, 63) || line.len > 1048576 || state.count < 0 || state.count > 64 { return -1; }
    if state.scope.len > 0 && state.scope[..] != ns { return -2; } var p = cloud_watch_val::Pool { .. }; let root, err = cloud_watch_val::parse_json(p, line); if err.len > 0 || root < 0 { return -1; }
    let event = cloud_watch_val::obj_get_str(p, root, "type"); let obj = cloud_watch_val::obj_get(p, root, "object");
    if event == "ERROR" {
        let code = cloud_watch_val::obj_get_int(p, obj, "code", 0);
        if code >= 400 && code <= 599 { return code; } return -1;
    }
    let meta = cloud_watch_val::obj_get(p, obj, "metadata");
    let ver = cloud_watch_val::obj_get_str(p, meta, "resourceVersion"); if !token(ver, 255) { return -1; }
    if event == "BOOKMARK" { changed = false; state.scope = ns; state.version = ver; return 0; }
    let name = cloud_watch_val::obj_get_str(p, meta, "name"); let uid = cloud_watch_val::obj_get_str(p, meta, "uid");
    if !token(name, 253) || !token(uid, 128) { return -1; }
    if cloud_watch_val::obj_get_str(p, meta, "namespace") != ns { return -2; }
    var pos = state.count; for i in state.count { if state.items[i].name[..] == name { pos = i; break; } }
    if event == "DELETED" {
        if pos < state.count && state.items[pos].uid[..] != uid { return -2; }
        changed = pos < state.count;
        if changed { state.count -= 1; state.items[pos] = state.items[state.count]; state.items[state.count] = Resource { .. }; }
    } else if event == "ADDED" || event == "MODIFIED" {
        if pos == 64 { return -3; }
        if pos < state.count && state.items[pos].uid[..] != uid && event == "MODIFIED" { return -2; }
        changed = pos == state.count || state.items[pos].uid[..] != uid || state.items[pos].version[..] != ver;
        state.items[pos] = Resource { name, uid, ver }; if pos == state.count { state.count += 1; }
    } else { return -1; }
    state.scope = ns; state.version = ver; return 0;
}
// Caller owns the decoded NDJSON stream and pending bytes. Discard both on failure.
fn read_event(fd: i64, ms: i64, ns: const u8[:], pending: u8[>..]&, state: Snapshot&, changed: bool&) -> i64 {
    if fd <= 0 || ms < 1 || ms > 60000 { return -1; }
    let until = clock_ns() + ms * 1000000;
    loop {
        let stop = find(pending, "\n");
        if stop >= 0 {
            let rc = watch_changes(ns, pending[0..stop], state, changed); if rc != 0 { return rc; }
            let tail = str(pending[stop + 1..]); pending.clear(); pending.append(tail); return 0;
        }
        if pending.len > 1048576 { return -1; }
        let left = until - clock_ns(); if left <= 0 { return -4; }
        let ms_left = ((left + 999999) / 1000000) as i32;
        if !net::set_timeout(fd, ms_left, ms_left) { return -5; }
        let n = net::read(fd, pending, 4096); if n == -2 { return -4; } if n <= 0 { return -5; }
    }
}
// A single ordered list/watch consumer. Start a new transport after 410.
// The previous live image remains readable (stale) until a whole list arrives.
struct Session {
    ns:   u8[..63], api: u8[..253], kind: u8[..128],
    live: Snapshot   = Snapshot { .. }, draft: Snapshot = Snapshot { .. },
    next: u8[..2048] = "", pages: i64 = 0, watching: bool = false,
}
fn restart(s: Session&) {
    s.draft = Snapshot { .. }; s.next = ""; s.pages = 0; s.watching = false;
}
fn encode_query(text: const u8[:], out: u8[>..]&) {
    let hex = "0123456789ABCDEF";
    for c in text {
        if ascii::is_alnum(c) || c == 45 || c == 46 || c == 95 || c == 126 { out.push(c); }
        else { out.push(37); out.push(hex[c >> 4]); out.push(hex[c & 15]); }
    }
}
fn query(s: const Session&) -> u8[>..] {
    var out = str("");
    if s.watching {
        out.append("?watch=true&allowWatchBookmarks=true&resourceVersion="); encode_query(s.live.version, out);
    } else {
        out.append("?limit=64"); if s.next.len > 0 { out.append("&continue="); encode_query(s.next, out); }
    }
    return out;
}
fn page(s: Session&, requested: const u8[:], status: i64, body: const u8[:]) -> i64 {
    if s.watching || requested != s.next[..] { return -6; }
    var ok = false; defer { if !ok { restart(s); } }
    if status != 200 { return if status >= 400 && status <= 599 { status } else { -1 }; }
    if !token(s.ns, 63) || !token(s.api, 253) || !token(s.kind, 128) || body.len > 1048576 || s.pages >= 64 { return -1; }
    var p = cloud_watch_val::Pool { .. }; let root, err = cloud_watch_val::parse_json(p, body);
    if root < 0 || err.len != 0 { return -1; }
    if cloud_watch_val::obj_get_str(p, root, "apiVersion") != s.api[..] || cloud_watch_val::obj_get_str(p, root, "kind") != str(s.kind, "List") { return -2; }
    let meta = cloud_watch_val::obj_get(p, root, "metadata"); let rv = cloud_watch_val::obj_get_str(p, meta, "resourceVersion");
    let cont = cloud_watch_val::obj_get(p, meta, "continue"); let next = cloud_watch_val::as_str(p, cont);
    if !token(rv, 255) || (cont >= 0 && p.vals[cont].kind != cloud_watch_val::KIND_STR) { return -1; }
    if next.len > 0 && (!token(next, 2048) || next == requested || s.pages == 63) { return -1; }
    if s.pages > 0 && (s.draft.version[..] != rv || s.draft.scope[..] != s.ns[..]) { return -2; }
    let items = cloud_watch_val::obj_get(p, root, "items");
    if items < 0 || p.vals[items].kind != cloud_watch_val::KIND_ARR { return -1; }
    let count = cloud_watch_val::arr_len(p, items);
    if s.draft.count < 0 || count + s.draft.count > 64 { return -3; }
    for i in count {
        let obj = cloud_watch_val::arr_get(p, items, i);
        if cloud_watch_val::obj_has(p, obj, "kind") && cloud_watch_val::obj_get_str(p, obj, "kind") != s.kind[..] { return -2; }
        if cloud_watch_val::obj_has(p, obj, "apiVersion") && cloud_watch_val::obj_get_str(p, obj, "apiVersion") != s.api[..] { return -2; }
        let m = cloud_watch_val::obj_get(p, obj, "metadata");
        if cloud_watch_val::obj_get_str(p, m, "namespace") != s.ns[..] { return -2; }
        let name = cloud_watch_val::obj_get_str(p, m, "name"); let uid = cloud_watch_val::obj_get_str(p, m, "uid");
        let version = cloud_watch_val::obj_get_str(p, m, "resourceVersion");
        if !token(name, 253) || !token(uid, 128) || !token(version, 255) { return -1; }
        for j in s.draft.count { if s.draft.items[j].name[..] == name || s.draft.items[j].uid[..] == uid { return -2; } }
        s.draft.items[s.draft.count] = Resource { name, uid, version }; s.draft.count += 1;
    }
    s.draft.scope = s.ns; s.draft.version = rv; s.pages += 1; s.next = next;
    if next.len == 0 { s.live = s.draft; restart(s); s.watching = true; }
    ok = true; return 0;
}
fn observe(s: Session&, status: i64, line: const u8[:], changed: bool&) -> i64 {
    if !s.watching { return -6; }
    if status != 200 {
        if status == 410 { restart(s); }
        return if status >= 400 && status <= 599 { status } else { -1 };
    }
    if line.len > 1048576 { return -1; }
    var p = cloud_watch_val::Pool { .. }; let root, err = cloud_watch_val::parse_json(p, line);
    if root < 0 || err.len != 0 { return -1; }
    if cloud_watch_val::obj_get_str(p, root, "type") != "ERROR" {
        let obj = cloud_watch_val::obj_get(p, root, "object");
        if cloud_watch_val::obj_get_str(p, obj, "apiVersion") != s.api[..] || cloud_watch_val::obj_get_str(p, obj, "kind") != s.kind[..] { return -2; }
    }
    let rc = watch_changes(s.ns, line, s.live, changed);
    if rc == 410 { restart(s); } return rc;
}
