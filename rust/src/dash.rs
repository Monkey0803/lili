use serde_json::Value;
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
    let v = dash[kind]
        .as_array()?
        .iter()
        .filter(|x| {
            x["codecs"]
                .as_str()
                .is_some_and(|s| prefixes.iter().any(|prefix| s.starts_with(prefix)))
        })
        .max_by_key(|x| x["bandwidth"].as_u64())?;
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
    Some(format!(
        r#"<AdaptationSet id="{id}" contentType="{kind}" mimeType="{kind}/mp4" subsegmentAlignment="true"><Representation id="{id}" codecs="{codecs}" bandwidth="{bandwidth}"{size}><BaseURL>{url}</BaseURL><SegmentBase indexRange="{index}"><Initialization range="{init}"/></SegmentBase></Representation></AdaptationSet>"#
    ))
}

fn manifest(data: &[u8]) -> Option<String> {
    let envelope: Value = serde_json::from_slice(data).ok()?;
    let d = &envelope["data"]["dash"];
    let duration = d["duration"].as_u64()?;
    let video = track(d, "video", &["avc1", "avc3", "hvc1", "hev1", "av01"], 1)?;
    let audio = track(d, "audio", &["mp4a"], 2)?;
    Some(format!(
        r#"<?xml version="1.0" encoding="UTF-8"?><MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" mediaPresentationDuration="PT{duration}S" minBufferTime="PT1.5S"><Period start="PT0S" duration="PT{duration}S">{video}{audio}</Period></MPD>"#
    ))
}

// AVPlayer selects its DASH demuxer by URL. Only serve this short-lived static MPD, never proxy arbitrary URLs.
pub fn open(data: &[u8]) -> Option<String> {
    let body = manifest(data)?;
    let server = TcpListener::bind("127.0.0.1:0").ok()?;
    server.set_nonblocking(true).ok()?;
    let addr = server.local_addr().ok()?;
    let token = std::collections::hash_map::RandomState::new();
    use std::hash::BuildHasher;
    let path = format!("/{}.mpd", token.hash_one(&body));
    let url = format!("http://{addr}{path}");
    thread::Builder::new()
        .name("lili-mpd".into())
        .spawn(move || serve(server, path, body))
        .ok()?;
    Some(url)
}

fn serve(server: TcpListener, path: String, body: String) {
    use std::io::{BufRead, BufReader};
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(18) {
        let Ok((mut conn, _)) = server.accept() else {
            thread::sleep(Duration::from_millis(5));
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
        let head = line.starts_with(&format!("HEAD {path} "));
        if !head && !line.starts_with(&format!("GET {path} ")) {
            continue;
        }
        loop {
            line.clear();
            if !matches!(reader.read_line(&mut line), Ok(n) if n > 0) || line == "\r\n" {
                break;
            }
        }
        let headers = format!(
            "HTTP/1.1 200 OK\r\nContent-Type: application/dash+xml\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
            body.len()
        );
        if conn.write_all(headers.as_bytes()).is_ok()
            && !head
            && conn.write_all(body.as_bytes()).is_ok()
        {
            break;
        }
    }
}

#[test]
fn serves_audio_and_video() {
    let input = br#"{"data":{"dash":{"duration":10,
        "video":[{"baseUrl":"https://example.org/v?x=1&y=2","bandwidth":1000,"codecs":"avc1.1","width":320,"height":240,"SegmentBase":{"indexRange":"10-20","Initialization":"0-9"}}],
        "audio":[{"backupUrl":["https://example.org/a"],"bandwidth":100,"codecs":"mp4a.40.2","SegmentBase":{"indexRange":"20-30","Initialization":"0-19"}}]
    }}}"#;
    for codec in ["hvc1.1.6.L120.90", "hev1.1.6.L120.90", "av01.0.08M.08"] {
        let variant = std::str::from_utf8(input).unwrap().replace("avc1.1", codec);
        assert!(manifest(variant.as_bytes()).unwrap().contains(codec));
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
    assert!(manifest(br#"{"data":{"dash":{"duration":3,"video":[]}}}"#).is_none());
    assert_eq!(xml("a&b"), "a&amp;b");
}
