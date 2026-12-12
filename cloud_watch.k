namespace cloud_watch;
import std;
import .internal.cloud_watch_val;
import net;
import os;
struct Resource { name: u8[..253] = "", uid: u8[..128] = "", version: u8[..255] = "" }
struct Snapshot { scope: u8[..63] = "", version: u8[..255] = "", items: Resource[64] = [Resource { .. }; 64], count: i64 = 0 }
fn watch_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 410 { return "resource expired, relist required"; } if rc > 0 { return "service refused"; }
    if rc == -1 { return "invalid event"; } if rc == -2 { return "wrong namespace or stale identity"; } if rc == -3 { return "cache full"; } if rc == -4 { return "timeout"; } return "stream ended or failed";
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
