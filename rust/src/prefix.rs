// Optional size-limited video prefix attached to the MPD input. Only the
// selected representation can consume it. No client-controlled upstream URL.
use std::io::Write;

pub struct Prefix<'a> {
    pub data: &'a [u8],
    pub total: usize,
    pub cdn: &'a str,
}

impl Prefix<'_> {
    pub fn respond(&self, out: &mut impl Write, range: &str, head: bool) -> std::io::Result<usize> {
        let total = self.total;
        if head {
            return write!(
                out,
                "HTTP/1.1 200 OK\r\nContent-Length: {total}\r\nContent-Type: video/mp4\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n"
            ).map(|_| 0);
        }
        if let Some((start, end)) = range.strip_prefix("bytes=").and_then(|r| r.split_once('-'))
            && let Ok(first) = start.parse::<usize>()
            && let Ok(last) = end.parse::<usize>()
            && first <= last
            && last < self.data.len()
        {
            let bytes = &self.data[first..=last];
            write!(
                out,
                "HTTP/1.1 206 Partial Content\r\nContent-Type: video/mp4\r\nContent-Range: bytes {first}-{last}/{total}\r\nAccept-Ranges: bytes\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                bytes.len()
            )?;
            return out.write_all(bytes).map(|_| bytes.len());
        }
        write!(
            out,
            "HTTP/1.1 307 Temporary Redirect\r\nLocation: {}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
            self.cdn
        ).map(|_|0)
    }
}

#[test]
fn exact_range_or_cdn() {
    let item = Prefix {
        data: b"abcdefgh",
        total: 20,
        cdn: "https://example.org/a",
    };
    for (range, expected) in [
        ("bytes=2-4", "cde"),
        ("bytes=0-7", "abcdefgh"),
        ("bytes=5-8", "307"),
        ("bytes=6-", "307"),
        ("bytes=5-1", "307"),
    ] {
        let mut out = Vec::new();
        item.respond(&mut out, range, false).unwrap();
        assert!(String::from_utf8(out).unwrap().contains(expected));
    }
}
