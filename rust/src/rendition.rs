use serde_json::Value;
use std::ffi::CString;
use std::io::{self, Write};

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

pub struct Rendition {
    urls: Vec<CString>,
    current: std::cell::Cell<usize>,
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
                    && !urls.iter().any(|u| u.as_bytes() == mirror.as_bytes())
                {
                    urls.push(CString::new(mirror).ok()?);
                }
            }
        }
        Some(Self {
            urls,
            current: std::cell::Cell::new(0),
            agent: CString::new(meta["agent"].as_str()?).ok()?,
            referer: CString::new(meta["referer"].as_str()?).ok()?,
        })
    }
    pub fn url(&self) -> &str {
        self.urls[0].to_str().unwrap()
    }

    pub fn fetch(&self, first: u64, out: &mut [u8]) -> u64 {
        for offset in 0..self.urls.len() {
            let index = (self.current.get() + offset) % self.urls.len();
            let size = self.read(&self.urls[index], first, out);
            if size > 0 {
                self.current.set(index);
                return size;
            }
        }
        0
    }
    #[cfg(target_env = "ohos")]
    fn read(&self, url: &CString, first: u64, out: &mut [u8]) -> u64 {
        use std::ffi::c_char;
        unsafe extern "C" {
            fn lili_range(
                url: *const c_char,
                agent: *const c_char,
                referer: *const c_char,
                first: u64,
                output: *mut u8,
                length: usize,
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
            )
        }
    }
    #[cfg(not(target_env = "ohos"))]
    fn read(&self, _: &CString, _: u64, _: &mut [u8]) -> u64 {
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
    mut fetch: impl FnMut(u64, &mut [u8]) -> u64,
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
        let total = fetch(pos, &mut buf[..len]);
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
                "Content-Length: {}\r\nContent-Type: video/mp4\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n",
                last - pos + 1
            )?;
            if head {
                return Ok(());
            }
        } else if total != size {
            return Err(io::ErrorKind::UnexpectedEof.into());
        }
        let n = (last - pos + 1).min(len as u64) as usize;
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
        respond(&mut result, "bytes=120-", false, |pos, buf| {
            starts.push(pos);
            assert!(buf.len() <= 1048576);
            buf.fill(42);
            1048700
        })
        .unwrap();
        assert_eq!(starts, [120, 1048696]);
        assert!(result.starts_with(b"HTTP/1.1 206 Partial Content\r\nContent-Range: bytes 120-1048699/1048700\r\nContent-Length: 1048580\r\n"));
        assert!(result.ends_with(&[42; 4]));
        result.clear();
        respond(&mut result, "bytes=10-12", true, |_, buf| {
            assert_eq!(buf.len(), 1);
            100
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
            respond(&mut result, range, false, |_, _| panic!()).unwrap();
            assert!(result.starts_with(b"HTTP/1.1 416"));
        }
        let mut result = Vec::new();
        respond(&mut result, "bytes=0-10", false, |_, _| 0).unwrap();
        assert!(result.starts_with(b"HTTP/1.1 502"));
    }
}
