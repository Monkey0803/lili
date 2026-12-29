use crate::prefix::Prefix;
use crate::relay_stats::{self, Session};
use crate::rendition::{self, Rendition};
use serde_json::Value;
use std::collections::HashMap;
use std::sync::atomic::Ordering;

#[unsafe(no_mangle)]
pub extern "C" fn lili_close(port: u16) -> u32 {
    let Some(count) = relay_stats::close(port) else {
        return 0;
    };
    // Wake the blocking listener on teardown instead of polling throughout playback.
    let _ = std::net::TcpStream::connect_timeout(
        &([127, 0, 0, 1], port).into(),
        Duration::from_millis(2),
    );
    count
}
use std::{
    io::{Read, Write},
    net::TcpListener,
    thread,
    time::{Duration, Instant},
};

fn xml(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
}

fn track(dash: &Value, kind: &str, prefixes: &[&str], id: u8) -> Option<String> {
    let candidates = dash[kind]
        .as_array()?
        .iter()
        .filter(|x| {
            x["codecs"]
                .as_str()
                .is_some_and(|s| prefixes.iter().any(|prefix| s.starts_with(prefix)))
        })
        .collect::<Vec<_>>();
    let mut reps = String::new();
    let mut add = |v: &Value, rep: u8| -> Option<()> {
        let urls =
            std::iter::once(&v["baseUrl"]).chain(v["backupUrl"].as_array().into_iter().flatten());
        let url = urls
            .filter_map(Value::as_str)
            .find(|u| u.starts_with("https://"))?;
        let base = &v["SegmentBase"];
        let index = xml(base["indexRange"].as_str()?);
        let init = xml(base["Initialization"].as_str()?);
        let codecs = xml(v["codecs"].as_str()?);
        let bandwidth = v["bandwidth"].as_u64()?;
        let size = if kind == "video" {
            format!(
                " width=\"{}\" height=\"{}\"",
                v["width"].as_u64()?,
                v["height"].as_u64()?
            )
        } else {
            String::new()
        };
        let url = xml(url);
        reps.push_str(&format!(
        r#"<Representation id="{rep}" codecs="{codecs}" bandwidth="{bandwidth}"{size}><BaseURL>{url}</BaseURL><SegmentBase indexRange="{index}"><Initialization range="{init}"/></SegmentBase></Representation>"#
    ));
        Some(())
    };
    if kind == "video" {
        for (index, v) in candidates.iter().take(2).enumerate() {
            add(v, id + 2 * index as u8)?;
        }
    } else {
        add(
            candidates
                .into_iter()
                .max_by_key(|x| x["bandwidth"].as_u64())?,
            id,
        )?;
    }
    if reps.is_empty() {
        return None;
    }
    Some(format!(
        r#"<AdaptationSet id="{id}" contentType="{kind}" mimeType="{kind}/mp4">{reps}</AdaptationSet>"#
    ))
}

fn manifest(envelope: &Value) -> Option<String> {
    let d = &envelope["data"]["dash"];
    let duration = d["duration"].as_u64()?;
    let video = track(d, "video", &["avc1", "avc3", "hvc1", "hev1", "av01"], 1)?;
    let audio = track(d, "audio", &["mp4a"], 2)?;
    Some(format!(
        r#"<?xml version="1.0" encoding="UTF-8"?><MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" mediaPresentationDuration="PT{duration}S" minBufferTime="PT1.5S"><Period start="PT0S" duration="PT{duration}S">{video}{audio}</Period></MPD>"#
    ))
}

// The local URL selects the DASH demuxer. Only the manifest and its fixed track paths are served.
pub fn open(data: &[u8]) -> Option<String> {
    let mut chunks = data.splitn(2, |b| *b == 0);
    let json = chunks.next()?;
    let meta: Value = serde_json::from_slice(json).ok()?;
    let progressive = meta["progressive"].is_object();
    let mut body = if progressive {
        String::new()
    } else {
        manifest(&meta)?
    };
    let bytes = chunks.next().unwrap_or(&[]);
    if bytes.len() > 2097152 {
        return None;
    }
    let server = TcpListener::bind("127.0.0.1:0").ok()?;
    server.set_nonblocking(true).ok()?;
    let addr = server.local_addr().ok()?;
    let token = std::collections::hash_map::RandomState::new();
    use std::hash::BuildHasher;
    let extension = if progressive { "mp4" } else { "mpd" };
    let path = format!("/{}.{extension}", token.hash_one(&body));
    let url = format!("http://{addr}{path}");
    let port = addr.port();
    let mut tracks = HashMap::new();
    if progressive {
        if !bytes.is_empty() {
            return None;
        }
        tracks.insert(path.clone(), Rendition::new(&meta, &meta["progressive"])?);
    } else if meta["agent"].is_string() {
        let videos = meta["data"]["dash"]["video"].as_array()?;
        for (i, video) in videos.iter().take(2).enumerate() {
            let track = Rendition::new(&meta, video)?;
            let original = format!("<BaseURL>{}</BaseURL>", xml(track.url()));
            if !body.contains(&original) {
                return None;
            }
            let suffix = if i + 1 == videos.len() { "hd" } else { "v" };
            body = body.replacen(&original, &format!("<BaseURL>{url}/{suffix}</BaseURL>"), 1);
            tracks.insert(format!("{path}/{suffix}"), track);
        }
        if let Some(audio) = meta["data"]["dash"]["audio"]
            .as_array()?
            .iter()
            .filter(|x| x["codecs"].as_str().is_some_and(|s| s.starts_with("mp4a")))
            .max_by_key(|x| x["bandwidth"].as_u64())
            && let Some(track) = Rendition::new(&meta, audio)
        {
            let original = format!("<BaseURL>{}</BaseURL>", xml(track.url()));
            if body.contains(&original) {
                body = body.replacen(&original, &format!("<BaseURL>{url}/a</BaseURL>"), 1);
                tracks.insert(format!("{path}/a"), track);
            }
        }
    }
    let mut cached = None;
    if !bytes.is_empty() {
        let cdn = meta["data"]["dash"]["video"][0]["baseUrl"].as_str()?;
        let total = meta["prefixSize"].as_u64()? as usize;
        if !cdn.starts_with("https://") || cdn.chars().any(char::is_control) || total < bytes.len()
        {
            return None;
        }
        if tracks.is_empty() {
            body = body.replacen(
                &format!("<BaseURL>{}</BaseURL>", xml(cdn)),
                &format!("<BaseURL>{url}/v</BaseURL>"),
                1,
            );
        }
        cached = Some((bytes.to_vec(), total, cdn.to_string()));
    }
    let session = relay_stats::register(port);
    thread::Builder::new()
        .name("lili-mpd".into())
        .spawn(move || {
            let item = cached.as_ref().map(|(data, total, cdn)| Prefix {
                data,
                total: *total,
                cdn,
            });
            serve(server, path, body, item, &session, tracks);
            relay_stats::retire(port, &session);
        })
        .map_err(|_| lili_close(port))
        .ok()?;
    Some(url)
}

fn serve(
    server: TcpListener,
    path: String,
    body: String,
    cached: Option<Prefix<'_>>,
    session: &Session,
    tracks: HashMap<String, Rendition>,
) {
    use std::io::{BufRead, BufReader};
    let start = Instant::now();
    let mut served = false;
    let persistent = cached.is_some() || !tracks.is_empty();
    // One owner per representation. At most one active read and one queued socket per track.
    thread::scope(|scope| {
        let mut workers = HashMap::new();
        for (key, mut track) in tracks {
            let name = if key == path {
                "mp4".to_owned()
            } else {
                key.rsplit_once('/').unwrap().1.to_owned()
            };
            let prefix = cached
                .as_ref()
                .filter(|p| name != "a" && p.cdn == track.url());
            track.prepare(&name, prefix.map_or(0, |p| p.total as u64));
            // The native player reconnects on read timeout while old requests
            // are still waiting for the CDN. Keep only the newest pending socket.
            let pending = std::sync::Arc::new(std::sync::Mutex::new(
                None::<(std::net::TcpStream, String, bool)>,
            ));
            let (tx, rx) = std::sync::mpsc::sync_channel::<()>(1);
            workers.insert(key, (tx, pending.clone()));
            if thread::Builder::new()
                .name(format!("lili-{name}"))
                .spawn_scoped(scope, move || {
                    let mut disk = std::mem::take(&mut track.reserve);
                    let mut filling = false;
                    // RCP exposes a complete range only after its last byte. Feed
                    // the MP4 demuxer early instead of holding the first MiB.
                    let mut bootstrap: usize = if name == "mp4" { 512 * 1024 } else { 0 };
                    loop {
                        let signal = if disk.dir.is_empty() {
                            rx.recv().ok()
                        } else {
                            use std::sync::mpsc::RecvTimeoutError;
                            match rx.recv_timeout(if filling {
                                Duration::ZERO
                            } else {
                                Duration::from_millis(500)
                            }) {
                                Ok(r) => Some(r),
                                Err(RecvTimeoutError::Disconnected) => None,
                                Err(RecvTimeoutError::Timeout) => {
                                    if session.closed.load(Ordering::Acquire) {
                                        break;
                                    }
                                    filling = disk
                                        .fill(session, &name, |pos, buf| track.prefetch(pos, buf));
                                    continue;
                                }
                            }
                        };
                        if signal.is_none() {
                            break;
                        }
                        let Some((mut conn, range, head)) = pending.lock().unwrap().take() else {
                            continue;
                        };
                        filling = false;
                        if session.closed.load(Ordering::Acquire) {
                            break;
                        }
                        let mut hits = 0;

                        let _ = rendition::respond(
                            &mut conn,
                            &range,
                            head,
                            if name == "a" { "audio" } else { "video" },
                            |pos, buf| {
                                if session.closed.load(Ordering::Acquire) {
                                    return (0, 0);
                                }
                                if let Some(item) = prefix
                                    && let Some(bytes) = item
                                        .data
                                        .get(pos as usize..)
                                        .and_then(|s| s.get(..buf.len()))
                                {
                                    buf.copy_from_slice(bytes);
                                    hits += buf.len() as u32;
                                    disk.observe(pos, buf, item.total as u64);
                                    return (item.total as u64, buf.len());
                                }
                                let n = disk.read(pos, buf);
                                if n > 0 {
                                    session.reused.fetch_add(n as u64, Ordering::Relaxed);
                                    return (disk.total(), n);
                                }
                                let len = if bootstrap > 0 {
                                    buf.len().min(64 * 1024)
                                } else {
                                    buf.len()
                                };
                                let buf = &mut buf[..len];
                                let size =
                                    session.demand(&name, || track.fetch(pos, buf, session, &name));
                                if !head && size > 0 {
                                    bootstrap = bootstrap.saturating_sub(len);
                                    disk.observe(pos, buf, size);
                                }
                                (size, buf.len())
                            },
                        );
                        session.hits.fetch_add(hits, Ordering::Relaxed);
                    }
                })
                .is_err()
            {
                return;
            }
        }
        // A rapid back or MP4 fallback can close the session before the first MPD request.
        while (served || start.elapsed() < Duration::from_secs(18))
            && !session.closed.load(Ordering::Acquire)
        {
            let Ok((mut conn, _)) = server.accept() else {
                thread::sleep(Duration::from_millis(4));
                continue;
            };
            // Some platforms inherit O_NONBLOCK from the listener. Read the full request.
            if conn.set_nonblocking(false).is_err() {
                continue;
            }
            let timeout = Some(Duration::from_secs(1));
            let _ = conn.set_read_timeout(timeout);
            let _ = conn.set_write_timeout(timeout);
            let mut reader = BufReader::new((&conn).take(8192));
            let mut line = String::new();
            if reader.read_line(&mut line).is_err() {
                continue;
            }
            let Some(resource) = line.split_whitespace().nth(1) else {
                continue;
            };
            let track = workers.get(resource);
            let direct = resource == path;
            let prefix = cached
                .as_ref()
                .filter(|_| workers.is_empty() && resource == format!("{path}/v"));
            if resource != path && track.is_none() && prefix.is_none() {
                continue;
            }
            let head = line.starts_with(&format!("HEAD {resource} "));
            let mut range = String::new();
            if !head && !line.starts_with(&format!("GET {resource} ")) {
                continue;
            }
            loop {
                line.clear();
                if !matches!(reader.read_line(&mut line), Ok(n) if n > 0) || line == "\r\n" {
                    break;
                }
                if let Some((key, value)) = line.split_once(':')
                    && key.eq_ignore_ascii_case("range")
                {
                    range = value.trim().to_owned();
                }
            }
            if let Some(worker) = track {
                if !served && direct {
                    served = true;
                    let _ = server.set_nonblocking(false);
                }
                let (wake, pending) = worker;
                *pending.lock().unwrap() = Some((conn, range, head));
                let _ = wake.try_send(());
                continue;
            }
            if let Some(prefix) = prefix {
                if let Ok(bytes) = prefix.respond(&mut conn, &range, head) {
                    session.hits.fetch_add(bytes as u32, Ordering::Relaxed);
                }
                continue;
            }
            let headers = format!(
                "HTTP/1.1 200 OK\r\nContent-Type: application/dash+xml\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                body.len()
            );
            if conn.write_all(headers.as_bytes()).is_ok()
                && !head
                && conn.write_all(body.as_bytes()).is_ok()
            {
                if !persistent {
                    break;
                }
                served = true;
                let _ = server.set_nonblocking(false);
            }
        }
    });
}

#[test]
fn serves_audio_and_video() {
    let input = br#"{"data":{"dash":{"duration":10,
        "video":[{"baseUrl":"https://example.org/v?x=1&y=2","bandwidth":1000,"codecs":"avc1.1","width":320,"height":240,"SegmentBase":{"indexRange":"10-20","Initialization":"0-9"}}],
        "audio":[{"backupUrl":["https://example.org/a"],"bandwidth":100,"codecs":"mp4a.40.2","SegmentBase":{"indexRange":"20-30","Initialization":"0-19"}}]
    }}}"#;
    for codec in ["hvc1.1.6.L120.90", "hev1.1.6.L120.90", "av01.0.08M.08"] {
        let variant = std::str::from_utf8(input).unwrap().replace("avc1.1", codec);
        assert!(
            manifest(&serde_json::from_str(&variant).unwrap())
                .unwrap()
                .contains(codec)
        );
    }
    let url = open(input).unwrap();
    let (host, path) = url
        .strip_prefix("http://")
        .unwrap()
        .split_once('/')
        .unwrap();
    let mut conn = std::net::TcpStream::connect(host).unwrap();
    conn.set_read_timeout(Some(Duration::from_secs(2))).unwrap();
    write!(conn, "GET /{path} HTTP/1.1\r\nHost: {host}\r\n\r\n").unwrap();
    let mut body = String::new();
    conn.read_to_string(&mut body).unwrap();
    assert!(body.starts_with("HTTP/1.1 200"));
    assert!(body.contains("https://example.org/v?x=1&amp;y=2"));
    assert!(body.contains("https://example.org/a"));
    assert_eq!(body.matches("<AdaptationSet ").count(), 2);
}

#[test]
fn rejects_missing_audio() {
    assert!(manifest(&serde_json::json!({"data":{"dash":{"duration":3,"video":[]}}})).is_none());
    assert_eq!(xml("a&b"), "a&amp;b");
}

#[test]
fn cancelled_prefix_drops_listener_before_manifest_request() {
    let server = TcpListener::bind("127.0.0.1:0").unwrap();
    server.set_nonblocking(true).unwrap();
    let addr = server.local_addr().unwrap();
    let port = addr.port();
    let session = relay_stats::register(port);
    let handle = thread::spawn(move || {
        let prefix = Prefix {
            data: b"abcd",
            total: 99,
            cdn: "https://example.org/video",
        };
        serve(
            server,
            "/test.mpd".into(),
            String::new(),
            Some(prefix),
            &session,
            HashMap::new(),
        );
    });
    lili_close(port);
    let start = Instant::now();
    while !handle.is_finished() && start.elapsed() < Duration::from_secs(2) {
        thread::sleep(Duration::from_millis(5));
    }
    assert!(handle.is_finished());
    handle.join().unwrap();
}

#[test]
fn prefix_is_bound_to_only_the_first_video_and_can_be_closed() {
    check_prefix(false);
}

#[test]
fn adaptive_cache_miss_stays_on_the_local_track() {
    check_prefix(true);
}

#[cfg(test)]
fn check_prefix(relay: bool) {
    let mut data=br#"{"prefixSize":99,"data":{"dash":{"duration":1,"video":[
    {"baseUrl":"https://example.org/low","width":320,"height":180,"codecs":"avc1.1","bandwidth":100,"SegmentBase":{"indexRange":"10-20","Initialization":"0-9"}},
    {"baseUrl":"https://example.org/high","width":640,"height":360,"codecs":"avc1.1","bandwidth":200,"SegmentBase":{"indexRange":"10-20","Initialization":"0-9"}}],
    "audio":[{"baseUrl":"https://example.org/audio","codecs":"mp4a.1","bandwidth":10,"SegmentBase":{"indexRange":"10-20","Initialization":"0-9"}}]}}}"#.to_vec();
    if relay {
        let mut meta: Value = serde_json::from_slice(&data).unwrap();
        meta["data"]["dash"]["audio"][0]["baseUrl"] = "https://test.bilivideo.com/audio".into();
        meta["agent"] = "test".into();
        meta["referer"] = "https://www.bilibili.com/".into();
        for i in 0..2 {
            meta["data"]["dash"]["video"][i]["baseUrl"] =
                format!("https://test.bilivideo.com/{i}").into();
        }
        data = serde_json::to_vec(&meta).unwrap();
    }
    data.extend_from_slice(b"\0abcd");
    let url = open(&data).unwrap();
    let (host, path) = url
        .strip_prefix("http://")
        .unwrap()
        .split_once('/')
        .unwrap();
    let fetch = |suffix: &str, range: &str| {
        let mut socket = std::net::TcpStream::connect(host).unwrap();
        socket
            .set_read_timeout(Some(Duration::from_secs(2)))
            .unwrap();
        write!(
            socket,
            "GET /{path}{suffix} HTTP/1.1\r\nHost: {host}\r\nRange: bytes={range}\r\n\r\n"
        )
        .unwrap();
        let mut reply = String::new();
        socket.read_to_string(&mut reply).unwrap();
        reply
    };
    let mpd = fetch("", "0-");
    assert!(mpd.contains(&format!("{url}/v")));
    if relay {
        assert!(mpd.contains(&format!("{url}/hd")));
        assert!(!mpd.contains("test.bilivideo.com"));
        // No upstream on the host. Neither the HD track nor a low-track miss
        // may leak a CDN redirect or reuse bytes from another representation.
        assert!(fetch("/hd", "1-3").starts_with("HTTP/1.1 502"));
        assert!(fetch("/v", "4-6").starts_with("HTTP/1.1 502"));
    } else {
        assert!(mpd.contains("https://example.org/high"));
        assert!(fetch("/v", "4-6").contains("Location: https://example.org/low"));
    }
    if relay {
        assert!(mpd.contains(&format!("{url}/a")));
        assert!(fetch("/a", "1-3").contains("502"));
    } else {
        assert!(mpd.contains("https://example.org/audio"));
    }
    assert_eq!(mpd.matches("<Representation ").count(), 3);
    assert!(fetch("/v", "1-3").ends_with("bcd"));
    assert_eq!(
        lili_close(host.split_once(':').unwrap().1.parse().unwrap()),
        3
    );
}

#[test]
fn audio_and_video_must_overlap() {
    let server = TcpListener::bind("127.0.0.1:0").unwrap();
    server.set_nonblocking(true).unwrap();
    let addr = server.local_addr().unwrap();
    let session = relay_stats::register(addr.port());
    let tracks =
        ["a", "v"]
            .into_iter()
            .map(|name| {
                (format!("/m/{name}"),Rendition::new(
        &serde_json::json!({"agent":"ua","referer":"ref"}),
        &serde_json::json!({"baseUrl":format!("https://overlap.bilivideo.com/{name}")})).unwrap())
            })
            .collect();
    let handle =
        thread::spawn(move || serve(server, "/m".into(), String::new(), None, &session, tracks));
    let sockets = ["a", "v"].map(|name| {
        let mut socket = std::net::TcpStream::connect(addr).unwrap();
        socket
            .set_read_timeout(Some(Duration::from_secs(4)))
            .unwrap();
        write!(socket, "GET /m/{name} HTTP/1.1\r\nRange: bytes=0-2\r\n\r\n").unwrap();
        socket
    });
    for (mut s, kind) in sockets.into_iter().zip(["audio", "video"]) {
        let mut reply = String::new();
        s.read_to_string(&mut reply).unwrap();
        assert!(reply.contains(&format!("Content-Type: {kind}/mp4")));
        assert!(reply.ends_with("AAA"));
    }
    lili_close(addr.port());
    handle.join().unwrap();
}

#[test]
fn reconnects_during_outage_keep_newest_range_and_do_not_return_503() {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    listener.set_nonblocking(true).unwrap();
    let addr = listener.local_addr().unwrap();
    let session = relay_stats::register(addr.port());
    relay_stats::lili_window(addr.port(), 0, 0, 2, 0);
    let track = Rendition::new(
        &serde_json::json!({"agent":"ua","referer":"ref"}),
        &serde_json::json!({"baseUrl":"https://test.bilivideo.com/video"}),
    )
    .unwrap();
    let live = session.clone();
    let worker = thread::spawn(move || {
        serve(
            listener,
            "/m".into(),
            String::new(),
            None,
            &live,
            HashMap::from([("/m/hd".into(), track)]),
        )
    });
    let connect = |path: &str| {
        let mut socket = std::net::TcpStream::connect(addr).unwrap();
        socket
            .set_read_timeout(Some(Duration::from_secs(2)))
            .unwrap();
        write!(socket, "GET {path} HTTP/1.1\r\nRange: bytes=0-2\r\n\r\n").unwrap();
        socket
    };
    let mut sockets: Vec<_> = (0..5).map(|_| connect("/m/hd")).collect();
    // Manifest reply is a barrier: all preceding sockets have been accepted.
    let mut manifest = String::new();
    connect("/m").read_to_string(&mut manifest).unwrap();
    assert!(manifest.contains("200 OK"));
    assert!(session.tracks.lock().unwrap().is_empty());
    relay_stats::lili_window(addr.port(), 0, 0, 0, 0);
    let mut response = String::new();
    sockets
        .last_mut()
        .unwrap()
        .read_to_string(&mut response)
        .unwrap();
    // Host test transport deliberately fails. The newest request got through.
    assert!(response.contains("502 Bad Gateway"));
    lili_close(addr.port());
    worker.join().unwrap();
}
