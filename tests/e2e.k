import std;
import cloud_watch from "..";
import net;
fn main() {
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
