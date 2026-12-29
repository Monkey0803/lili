use crate::relay_stats::{RangeReport, Session};
use serde_json::Value;
use std::ffi::CString;
use std::io::{self, Write};
use std::sync::atomic::Ordering;
use std::time::Instant;

fn allowed(url: &str) -> Option<()> {
    let host = url.strip_prefix("https://")?.split_once('/')?.0;
    let host = host.strip_suffix(":8082").unwrap_or(host);
    (host
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || b == b'.' || b == b'-')
        && (host.ends_with(".bilivideo.com") || host.ends_with(".bilivideo.cn"))
        && !url.chars().any(char::is_control))
    .then_some(())
}

// SAFETY: the RCP header must be a live NUL-terminated string for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lili_cdn(ptr: *const std::ffi::c_char) -> bool {
    !ptr.is_null()
        && unsafe { std::ffi::CStr::from_ptr(ptr) }
            .to_str()
            .ok()
            .and_then(allowed)
            .is_some()
}

use std::cell::Cell;
use std::sync::Mutex;

// Store only the most recent authority for each media kind, never a signed URL.
struct Host {
    route: i64,
    authority: String,
    at: Instant,
}
static RECENT: Mutex<[Option<Host>; 2]> = Mutex::new([None, None]);
fn authority(url: &CString) -> &str {
    url.to_str().unwrap()[8..].split('/').next().unwrap()
}
fn path(url: &str) -> &str {
    url[8..]
        .split_once('/')
        .unwrap()
        .1
        .split(['?', '#'])
        .next()
        .unwrap()
}

pub struct Rendition {
    pub reserve: crate::reserve::Reserve,
    route: i64,
    invalid: Cell<u8>,
    total: Cell<u64>,
    tag: Cell<[[u8; 32]; 4]>,
    urls: Vec<CString>,
    current: Cell<usize>,
    agent: CString,
    referer: CString,
}

impl Rendition {
    pub fn new(meta: &Value, track: &Value) -> Option<Self> {
        let url = track["baseUrl"].as_str()?;
        allowed(url)?;
        let mut urls = vec![CString::new(url).ok()?];
        if let Some(mirrors) = track["backupUrl"].as_array() {
            for mirror in mirrors.iter().take(2).filter_map(Value::as_str) {
                if allowed(mirror).is_some()
                    && path(mirror) == path(url)
                    && !urls.iter().any(|u| u.as_bytes() == mirror.as_bytes())
                {
                    urls.push(CString::new(mirror).ok()?);
                }
            }
        }
        let mut reserve = crate::reserve::Reserve::default();
        if let Some(dir) = meta["cacheDir"].as_str()
            && !dir.is_empty()
            && meta["progressive"].is_object()
        {
            reserve.dir = dir.to_owned();
        } else if let Some(dir) = meta["cacheDir"].as_str()
            && !dir.is_empty()
            && let Some((start, end)) = track["SegmentBase"]["indexRange"]
                .as_str()
                .and_then(|range| range.split_once('-'))
            && let (Ok(start), Ok(end)) = (start.parse::<u64>(), end.parse::<u64>())
        {
            reserve.dir = dir.to_owned();
            reserve.index_start = start;
            reserve.index_end = end.saturating_add(1);
        }
        Some(Self {
            reserve,
            route: meta["route"].as_i64().unwrap_or(-1),
            invalid: Cell::new(0),
            total: Cell::new(0),
            tag: Cell::new([[0; 32]; 4]),
            urls,
            current: std::cell::Cell::new(0),
            agent: CString::new(meta["agent"].as_str()?).ok()?,
            referer: CString::new(meta["referer"].as_str()?).ok()?,
        })
    }
    pub fn url(&self) -> &str {
        self.urls[0].to_str().unwrap()
    }

    pub fn prepare(&self, name: &str, total: u64) {
        self.total.set(total);
        if self.route < 0 {
            return;
        }
        let mut recent = RECENT.lock().unwrap();
        for item in recent.iter_mut() {
            if item
                .as_ref()
                .is_some_and(|h| h.route != self.route || h.at.elapsed().as_secs() >= 120)
            {
                *item = None;
            }
        }
        if let Some(host) = &recent[(name == "a") as usize]
            && let Some(i) = self
                .urls
                .iter()
                .position(|u| authority(u) == host.authority)
        {
            self.current.set(i);
        }
    }

    // A speculative miss must not consume player retries, blacklist mirrors
    // or turn a usable session into an expired one.
    pub fn prefetch(&self, pos: u64, out: &mut [u8]) -> u64 {
        let mut report = RangeReport::default();
        let size = self.read(&self.urls[self.current.get()], pos, out, &mut report);
        let tag = self.tag.get();
        if size == self.total.get()
            && report.valid(pos, out.len(), size)
            && (tag[0][0] == 0 || tag == report.etag)
        {
            size
        } else {
            0
        }
    }

    pub fn fetch(&self, first: u64, out: &mut [u8], session: &Session, name: &str) -> u64 {
        self.fetch_with(first, out, session, name, |url, buf, report| {
            let size = self.read(url, first, buf, report);
            if report.valid(first, buf.len(), size) {
                size
            } else {
                0
            }
        })
    }
    fn fetch_with(
        &self,
        first: u64,
        out: &mut [u8],
        session: &Session,
        name: &str,
        mut read: impl FnMut(&CString, &mut [u8], &mut RangeReport) -> u64,
    ) -> u64 {
        for offset in 0..self.urls.len() {
            let index = (self.current.get() + offset) % self.urls.len();
            if session.closed.load(Ordering::Acquire) {
                return 0;
            }
            let mut report = RangeReport::default();
            let start = Instant::now();
            if self.invalid.get() & (1 << index) != 0 {
                continue;
            }
            session
                .tracks
                .lock()
                .unwrap()
                .entry(name.to_owned())
                .or_default()
                .pending = Some((first, out.len(), index));
            let mut size = read(&self.urls[index], out, &mut report);
            let tag = self.tag.get();
            let changed = size != 0
                && ((self.total.get() != 0 && size != self.total.get())
                    || (tag[0][0] != 0 && tag != report.etag));
            if changed || report.expired() {
                self.invalid.set(self.invalid.get() | (1 << index));
                size = 0;
            }
            if session.closed.load(Ordering::Acquire) {
                return 0;
            }
            {
                let mut tracks = session.tracks.lock().unwrap();
                let t = tracks.entry(name.to_owned()).or_default();
                t.pending = None;
                t.requests += 1;
                t.last = report;
                t.first = first;
                t.length = out.len();
                t.mirror = index;
                t.elapsed = start.elapsed().as_millis() as u64;
                if size > 0 {
                    self.total.set(size);
                    self.tag.set(report.etag);
                    t.total = size;
                    t.first_block
                        .get_or_insert((report.start_transfer_raw, t.elapsed));
                    t.bytes += size.saturating_sub(first).min(out.len() as u64);
                    t.exhausted = false;
                    t.refresh = false;
                } else {
                    t.failures += 1;
                    t.failure = Some((report.status, report.error, index));
                    t.refresh |= report.expired() || changed;
                }
            }
            if size > 0 {
                if self.route >= 0 {
                    RECENT.lock().unwrap()[(name == "a") as usize] = Some(Host {
                        route: self.route,
                        authority: authority(&self.urls[index]).into(),
                        at: Instant::now(),
                    });
                }
                self.current.set(index);
                return size;
            }
        }
        session
            .tracks
            .lock()
            .unwrap()
            .entry(name.to_owned())
            .or_default()
            .exhausted = true;
        0
    }
    #[cfg(target_env = "ohos")]
    fn read(&self, url: &CString, first: u64, out: &mut [u8], report: &mut RangeReport) -> u64 {
        use std::ffi::c_char;
        unsafe extern "C" {
            fn lili_range(
                url: *const c_char,
                agent: *const c_char,
                referer: *const c_char,
                first: u64,
                output: *mut u8,
                length: usize,
                report: *mut RangeReport,
            ) -> u64;
        }
        // C strings and the exclusive output slice live through this synchronous call.
        unsafe {
            lili_range(
                url.as_ptr(),
                self.agent.as_ptr(),
                self.referer.as_ptr(),
                first,
                out.as_mut_ptr(),
                out.len(),
                report,
            )
        }
    }
    #[cfg(not(target_env = "ohos"))]
    fn read(&self, _url: &CString, _first: u64, _out: &mut [u8], _report: &mut RangeReport) -> u64 {
        #[cfg(test)]
        if authority(_url) == "overlap.bilivideo.com" {
            use std::sync::Condvar;
            static GATE: (Mutex<usize>, Condvar) = (Mutex::new(0), Condvar::new());
            let mut n = GATE.0.lock().unwrap();
            *n += 1;
            GATE.1.notify_all();
            if GATE
                .1
                .wait_timeout_while(n, std::time::Duration::from_secs(2), |n| *n < 2)
                .unwrap()
                .1
                .timed_out()
            {
                return 0;
            }
            _report.first = _first;
            _report.last = _first + _out.len() as u64 - 1;
            _report.status = 206;
            _report.received = _out.len() as u64;
            _out.fill(65);
            return 100;
        }
        let _ = (&self.agent, &self.referer);
        0
    }
}

// The player may ask for an open-ended range. Bound each upstream read and
// stop on cancellation, a disconnected player, or inconsistent resource size.
pub fn respond(
    out: &mut impl Write,
    range: &str,
    head: bool,
    kind: &str,
    mut fetch: impl FnMut(u64, &mut [u8]) -> (u64, usize),
) -> io::Result<()> {
    let partial = !range.is_empty();
    let (mut pos, mut last) = if partial {
        let Some((a, b)) = range.strip_prefix("bytes=").and_then(|s| s.split_once('-')) else {
            return invalid(out);
        };
        let Ok(first) = a.parse::<u64>() else {
            return invalid(out);
        };
        let end = if b.is_empty() {
            u64::MAX
        } else if let Ok(n) = b.parse::<u64>() {
            n
        } else {
            return invalid(out);
        };
        if first > end || first > i64::MAX as u64 {
            return invalid(out);
        }
        (first, end)
    } else {
        (0, u64::MAX)
    };
    let mut buf = vec![
        0;
        if head {
            1
        } else {
            (last - pos).min(1024 * 1024 - 1) as usize + 1
        }
    ];
    let mut size = 0;
    loop {
        let len = ((last - pos).min(buf.len() as u64 - 1) + 1) as usize;
        let (total, available) = fetch(pos, &mut buf[..len]);
        if size == 0 {
            if total <= pos {
                return out.write_all(
                    b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
                );
            }
            size = total;
            last = last.min(size - 1);
            if partial {
                write!(
                    out,
                    "HTTP/1.1 206 Partial Content\r\nContent-Range: bytes {pos}-{last}/{size}\r\n"
                )?;
            } else {
                out.write_all(b"HTTP/1.1 200 OK\r\n")?;
            }
            write!(
                out,
                "Content-Length: {}\r\nContent-Type: {kind}/mp4\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n",
                last - pos + 1
            )?;
            if head {
                return Ok(());
            }
        } else if total != size {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        let n = (last - pos + 1).min(available as u64) as usize;
        if n == 0 || n > len {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        out.write_all(&buf[..n])?;
        pos += n as u64;
        if pos > last {
            return Ok(());
        }
    }
}

fn invalid(out: &mut impl Write) -> io::Result<()> {
    out.write_all(
        b"HTTP/1.1 416 Range Not Satisfiable\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fixture(route: i64) -> Rendition {
        Rendition::new(&serde_json::json!({"agent":"ua","referer":"ref","route":route}),
        &serde_json::json!({"baseUrl":"https://a.bilivideo.com/v","backupUrl":["https://b.bilivideo.com/v","https://c.bilivideo.com/wrong"]})).unwrap()
    }
    #[test]
    fn expired_mirror_and_changed_resource() {
        let t = fixture(12);
        let session = Session::default();
        let mut out = [0; 4];
        assert_eq!(t.urls.len(), 2);
        assert_eq!(
            t.fetch_with(0, &mut out, &session, "hd", |u, b, r| {
                if authority(u).starts_with("a.") {
                    r.status = 403;
                    b.fill(1);
                    return 0;
                }
                b.fill(2);
                r.etag[0][0] = 34;
                10
            }),
            10
        );
        assert_eq!(out, [2; 4]);
        for (route, index) in [(12, 1), (13, 0)] {
            let next = fixture(route);
            next.prepare("hd", 0);
            assert_eq!(next.current.get(), index);
        }
        assert_eq!(
            t.fetch_with(4, &mut out, &session, "hd", |u, _, _| {
                assert!(authority(u).starts_with("b."));
                10
            }),
            0
        );
        assert!(session.tracks.lock().unwrap()["hd"].exhausted);
        assert_eq!(
            t.fetch_with(4, &mut out, &session, "hd", |_, _, _| panic!()),
            0
        );
        let next = fixture(-1);
        next.prepare("v", 10);
        assert_eq!(next.fetch_with(0, &mut out, &session, "v", |_, _, _| 12), 0);
    }
    #[test]
    fn transport_failure_and_late_cancel_are_distinct() {
        let session = Session::default();
        let t = fixture(-1);
        let mut calls = 0;
        assert_eq!(
            t.fetch_with(0, &mut [0; 4], &session, "a", |_, _, r| {
                calls += 1;
                r.error = 1;
                if calls == 2 {
                    session.closed.store(true, Ordering::Release);
                    return 8;
                }
                0
            }),
            0
        );
        let tracks = session.tracks.lock().unwrap();
        assert_eq!(tracks["a"].failures, 1);
        assert_eq!(tracks["a"].bytes, 0);
        assert!(!tracks["a"].exhausted);
    }
    #[test]
    fn only_selected_track_and_approved_mirrors() {
        let meta = serde_json::json!({"agent":"ua","referer":"ref","data":{"dash":{"video":[
            {"baseUrl":"https://a.bilivideo.com/low"},
            {"baseUrl":"https://b.bilivideo.cn:8082/high","backupUrl":[
                "https://bad.bilivideo.com@elsewhere.org/v","https://c.bilivideo.com/high"
            ]}
        ]}}});
        let hd = Rendition::new(&meta, &meta["data"]["dash"]["video"][1]).unwrap();
        assert_eq!(hd.urls.len(), 2);
        assert_eq!(hd.url(), "https://b.bilivideo.cn:8082/high");
        assert_eq!(hd.urls[1].to_str().unwrap(), "https://c.bilivideo.com/high");
        for url in [
            "http://a.bilivideo.cn/v",
            "https://localhost/v",
            "https://a.bilivideo.cn:999/v",
            "https://a.bilivideo.com.bad.org/v",
            "https://a.bilivideo.com/x\r\n",
        ] {
            assert!(allowed(url).is_none());
        }
    }

    #[test]
    fn bounded_reads_and_exact_range_after_seek() {
        let mut result = Vec::new();
        let mut starts = Vec::new();
        respond(&mut result, "bytes=120-", false, "video", |pos, buf| {
            starts.push(pos);
            assert!(buf.len() <= 1048576);
            buf.fill(42);
            (1048700, buf.len())
        })
        .unwrap();
        assert_eq!(starts, [120, 1048696]);
        assert!(result.starts_with(b"HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 120-1048699/1048700\r\nContent-Length: 1048580\r\n"));
        assert!(result.ends_with(&[42; 4]));
        result.clear();
        respond(&mut result, "bytes=10-12", true, "video", |_, buf| {
            assert_eq!(buf.len(), 1);
            (100, buf.len())
        })
        .unwrap();
        assert!(result.ends_with(b"\r\n\r\n"));
    }

    #[test]
    fn invalid_ranges_never_fetch_and_failed_reads_do_not_report_success() {
        for range in [
            "bytes=8-2",
            "bytes=0-1,4-5",
            "bytes=-5",
            "bytes=18446744073709551615-",
        ] {
            let mut result = Vec::new();
            respond(&mut result, range, false, "video", |_, _| panic!()).unwrap();
            assert!(result.starts_with(b"HTTP/1.1 416"));
        }
        let mut result = Vec::new();
        respond(&mut result, "bytes=0-10", false, "video", |_, _| (0, 0)).unwrap();
        assert!(result.starts_with(b"HTTP/1.1 502"));
    }
}
