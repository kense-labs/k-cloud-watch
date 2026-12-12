import std;
import cloud_watch from "..";
import net;
fn main() { relist();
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
    assert(cloud_watch::watch_changes("other", mark, cache, changed) == -2 && cache.scope[..] == "sys"); print("E2E OK");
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
