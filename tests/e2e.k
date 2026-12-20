import std;
import cloud_watch from "..";
import cloud_watch.internal.cloud_watch_val;
import net;
fn main() { relist(); streaming();
    let l = net::listen_tcp("127.0.0.1", 0); assert(l > 0); defer net::close(l);
    let fd = net::connect_tcp("127.0.0.1", net::local_port(l), 1000); assert(fd > 0); defer net::close(fd);
    let peer = net::accept(l, 1000); assert(peer > 0); defer net::close(peer);
    let a = "{\"type\":\"ADDED\",\"object\":{\"metadata\":{\"name\":\"dns\",\"namespace\":\"sys\",\"uid\":\"u1\",\"resourceVersion\":\"a:5\"}}}\n";
    let mark = "{\"type\":\"BOOKMARK\",\"object\":{\"metadata\":{\"resourceVersion\":\"a:9\"}}}\n";
    let expired = "{\"type\":\"ERROR\",\"object\":{\"code\":410}}\n";
    var cache = cloud_watch::Snapshot { .. }; var changed = false; var buf = str(a[0..11]);
    assert(net::write_all(peer, str(a[11..], a, mark)));
    assert(cloud_watch::read_event(fd, 1000, "sys", buf, cache, changed) == 0 && changed && cache.count == 1);
    assert(cloud_watch::read_event(fd, 1000, "sys", buf, cache, changed) == 0 && !changed);
    assert(cloud_watch::read_event(fd, 1000, "sys", buf, cache, changed) == 0 && !changed && cache.version[..] == "a:9");
    assert(cloud_watch::read_event(fd, 20, "sys", buf, cache, changed) == -4);
    assert(net::write_all(peer, expired));
    assert(cloud_watch::read_event(fd, 1000, "sys", buf, cache, changed) == 410 && cache.count == 1 && cache.version[..] == "a:9");
    assert(cloud_watch::watch_changes("other", mark, cache, changed) == -2 && cache.scope[..] == "sys");
    exercise_val_branches();
    assert(cloud_watch::watch_changes("sys", "{\"type\":\"OTHER\",\"object\":{\"metadata\":{\"name\":\"x\",\"namespace\":\"sys\",\"uid\":\"u\",\"resourceVersion\":\"1\"}}}", cache, changed) == -1);
    var ws = cloud_watch::Snapshot { scope: "sys", .. };
    assert(cloud_watch::apply_record(ws, "sys", "ADDED", "n1", "u1", "1") == 0);
    assert(cloud_watch::apply_record(ws, "sys", "DELETED", "missing", "u2", "2") == -2);
    assert(cloud_watch::apply_record(ws, "sys", "BOGUS", "n1", "u1", "2") == -1);
    assert(cloud_watch::apply_record(ws, "sys", "DELETED", "n1", "u1", "2") == 0 && ws.count == 0);
    print("E2E OK");
}
fn list_page(rv: const u8[:], next: const u8[:], name: const u8[:], ns: const u8[:]) -> u8[>..] {
    return str("{\"apiVersion\":\"helm.cattle.io/v1\",\"kind\":\"HelmChartList\",\"metadata\":{\"resourceVersion\":\"", rv, "\",\"continue\":\"", next, "\"},\"items\":[{\"metadata\":{\"name\":\"", name, "\",\"uid\":\"u-", name, "\",\"namespace\":\"", ns, "\",\"resourceVersion\":\"opaque\"}}]}");
}
fn relist() {
    var s = cloud_watch::Session { ns: "sys", api: "helm.cattle.io/v1", kind: "HelmChart", .. };
    assert(cloud_watch::page(s, "", 200, list_page("old", "", "old", "sys")) == 0 && s.watching);
    var changed = false;
    assert(cloud_watch::observe(s, 200, "{\"type\":\"ERROR\",\"object\":{\"code\":410}}", changed) == 410 && !s.watching && s.live.count == 1);
    assert(cloud_watch::query(s)[..] == "?limit=64" && cloud_watch::observe(s, 200, "{}", changed) == -6);
    assert(cloud_watch::page(s, "", 200, list_page("r:2", "a+/=", "a", "sys")) == 0 && !s.watching && s.live.version[..] == "old");
    assert(cloud_watch::query(s)[..] == "?limit=64&continue=a%2B%2F%3D");
    assert(cloud_watch::page(s, "stale", 200, "{}") == -6 && s.pages == 1);
    assert(cloud_watch::page(s, "a+/=", 410, "") == 410 && s.pages == 0 && s.live.version[..] == "old");
    assert(cloud_watch::page(s, "", 200, list_page("r:3", "p", "a", "sys")) == 0);
    assert(cloud_watch::page(s, "p", 200, list_page("r:3", "", "b", "sys")) == 0 && s.watching && s.live.count == 2);
    assert(cloud_watch::query(s)[..] == "?watch=true&allowWatchBookmarks=true&resourceVersion=r%3A3");
    let event = "{\"type\":\"DELETED\",\"object\":{\"kind\":\"HelmChart\",\"apiVersion\":\"helm.cattle.io/v1\",\"metadata\":{\"namespace\":\"sys\",\"name\":\"b\",\"uid\":\"u-b\",\"resourceVersion\":\"r:4\"}}}";
    assert(cloud_watch::observe(s, 200, event, changed) == 0 && changed && s.live.count == 1 && s.live.items[0].name[..] == "a");
    assert(cloud_watch::observe(s, 410, "", changed) == 410 && !s.watching && s.live.version[..] == "r:4");
    assert(cloud_watch::page(s, "", 200, "{\"apiVersion\":\"helm.cattle.io/v1\",\"kind\":\"HelmChartList\",\"metadata\":{\"resourceVersion\":\"r:5\"},\"items\":[]}") == 0 && s.watching && s.live.count == 0);
}
fn streaming() {
    var from = cloud_watch::WatchList { "ns", "v1", "Service", .. };
    var to = cloud_watch::WatchList { "ns", "v1", "Service", .. };
    let marker = "{\"kind\":\"Service\",\"apiVersion\":\"v1\",\"metadata\":{\"resourceVersion\":\"r1\",\"annotations\":{\"k8s.io/initial-events-end\":\"true\"}}}";
    let other = "{\"kind\":\"Service\",\"apiVersion\":\"v1\",\"metadata\":{\"resourceVersion\":\"r2\"}}";
    let expired = "{\"type\":\"ERROR\",\"object\":{\"code\":410}}";
    var wire = str("");
    assert(cloud_watch::emit(from, "BOOKMARK", other, wire) == -6 && wire.len == 0);
    for j in 65 {
        let obj = str("{\"kind\":\"Service\",\"apiVersion\":\"v1\",\"metadata\":{\"name\":\"svc", j, "\",\"namespace\":\"ns\",\"uid\":\"u", j, "\",\"resourceVersion\":\"r0\"}}");
        wire.clear();
        let rc = cloud_watch::emit(from, "ADDED", obj, wire);
        if j == 64 { assert(rc == -3 && wire.len == 0 && from.pending.count == 64); break; }
        assert(rc == 0 && cloud_watch::ingest(to, wire) == 0 && to.pending.count == j + 1 && to.live.count == 0);
        assert(cloud_watch::ingest(to, wire) == -2 && to.pending.count == j + 1);
    }
    wire.clear(); assert(cloud_watch::emit(from, "BOOKMARK", marker, wire) == 0 && cloud_watch::ingest(to, wire) == 0);
    assert(to.synced && to.live.count == 64 && to.live.version[..] == "r1" && to.pending.count == 0);
    wire.clear(); assert(cloud_watch::emit(from, "BOOKMARK", other, wire) == 0 && cloud_watch::ingest(to, wire) == 0);
    assert(to.live.version[..] == "r2");
    assert(cloud_watch::ingest(to, expired) == 410 && !to.synced && to.live.count == 64);
    let fresh = "{\"kind\":\"Service\",\"apiVersion\":\"v1\",\"metadata\":{\"name\":\"a\",\"namespace\":\"ns\",\"uid\":\"n\",\"resourceVersion\":\"3\"}}";
    wire.clear();
    assert(cloud_watch::emit(to, "ADDED", str(fresh, ",\"other\":1"), wire) == -1 && wire.len == 0);
    assert(cloud_watch::emit(to, "ADDED", fresh, wire) == 0 && to.pending.count == 1 && to.live.count == 64);
    assert(cloud_watch::ingest(to, expired) == 410 && to.pending.count == 0 && to.live.count == 64);
    assert(cloud_watch::emit(to, "BOOKMARK", marker, wire) == 0 && to.synced && to.live.count == 0 && from.live.count == 64);
}
fn exercise_val_branches() {
    var vp = cloud_watch_val::Pool { .. };
    let rich = "{\"a\":null,\"b\":true,\"c\":false,\"d\":-7,\"e\":1.5,\"f\":1.0,\"g\":[],\"h\":[1,2],\"i\":{},\"s\":\"\\\"\\\\\\/\\b\\f\\n\\r\\t\\u0041\\u00e9\\u4e2d\\uD83D\\uDE00\"}";
    let rid, rerr = cloud_watch_val::parse_json(vp, rich);
    assert(rid >= 0 && rerr.len == 0);
    let bads = ["", "\"", "\"\\", "\"\\x\"", "\"\\u12\"", "\"\\uGGGG\"", "\"\x01\"", "{1}", "{\"a\"1}", "{\"a\":1", "{\"a\":1 2}", "{\"a\":@}", "[1", "[1 2]", "[@]", "-", "@", "1 2"];
    for b in bads { let bid, berr = cloud_watch_val::parse_json(vp, b); assert(bid < 0 && berr.len > 0); }
    let dup_id, dup_err = cloud_watch_val::parse_json(vp, "{\"a\":1,\"a\":2}"); assert(dup_id < 0 && dup_err.len > 0);
    let ksp = cloud_watch_val::intern(vp, "a"); cloud_watch_val::obj_set_span(vp, rid, ksp, cloud_watch_val::new_int(vp, 9));
    let empty_sp = cloud_watch_val::intern(vp, ""); assert(empty_sp.len == 0);
    assert(cloud_watch_val::as_str(vp, rid).len == 0 && cloud_watch_val::as_str(vp, -1).len == 0);
    let harr = cloud_watch_val::obj_get(vp, rid, "h");
    assert(cloud_watch_val::arr_get(vp, harr, 1) >= 0 && cloud_watch_val::arr_get(vp, harr, 99) == -1 && cloud_watch_val::arr_get(vp, -1, 0) == -1);
    assert(cloud_watch_val::obj_get(vp, -1, "a") == -1);
    assert(cloud_watch_val::obj_get_int(vp, rid, "e", 0) == 1 && cloud_watch_val::obj_get_int(vp, rid, "b", 77) == 77);
    let sid, serr = cloud_watch_val::parse_json(vp, "{\"n\":\"42\",\"bad\":\"x\"}"); assert(sid >= 0 && serr.len == 0);
    assert(cloud_watch_val::obj_get_int(vp, sid, "n", 0) == 42 && cloud_watch_val::obj_get_int(vp, sid, "bad", 9) == 9);
}
