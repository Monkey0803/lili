// One rolling extent per representation. Only the track worker touches its file.
// A DASH index is required: average bitrate is not a byte-to-time mapping.
use crate::relay_stats::Session;
use std::fs::File;
use std::os::unix::fs::FileExt;
use std::sync::atomic::Ordering;

#[derive(Clone, Copy, Default, PartialEq)]
pub struct Window {
    pub position: u64,
    pub target: u64,
    pub duration: u64,
    pub low: bool,
    pub offline: bool,
}

#[derive(Debug)]
struct Segment {
    end_ms: u64,
    end_byte: u64,
}

fn index(data: &[u8], start: u64, total: u64) -> Option<Vec<Segment>> {
    let mut pos = 0;
    let mut take = |len: usize| {
        let part = data.get(pos..pos + len)?;
        pos += len;
        Some(part.iter().fold(0u64, |a, b| a << 8 | *b as u64))
    };
    let size = take(4)?;
    if size > data.len() as u64 || take(4)? != u32::from_be_bytes(*b"sidx") as u64 {
        return None;
    }
    let width = match take(1)? {
        0 => 4,
        1 => 8,
        _ => return None,
    };
    take(7)?;
    let scale = take(4)?;
    let mut time = take(width)?;
    let mut offset = start.checked_add(size)?.checked_add(take(width)?)?;
    take(2)?;
    let count = take(2)?;
    if scale == 0 || 24 + 2 * width as u64 + 12 * count != size {
        return None;
    }
    let mut segments = Vec::new();
    for _ in 0..count {
        let bytes = take(4)?;
        let duration = take(4)?;
        take(4)?;
        if bytes == 0 || bytes >= 1 << 31 || duration == 0 {
            return None;
        }
        time = time.checked_add(duration)?;
        offset = offset.checked_add(bytes)?;
        if offset > total {
            return None;
        }
        segments.push(Segment {
            end_ms: time.checked_mul(1000)? / scale,
            end_byte: offset,
        });
    }
    Some(segments)
}

#[derive(Default)]
pub struct Reserve {
    pub dir: String,
    pub index_start: u64,
    pub index_end: u64,
    segments: Vec<Segment>,
    total: u64,
    file: Option<File>,
    // [first,end) is readable, cursor is the end of the last demand read.
    first: u64,
    end: u64,
    cursor: u64,
    cap: u64,
    disabled: bool,
}

#[cfg(target_env = "ohos")]
fn temporary(dir: &str, cap: u64) -> Option<File> {
    use std::os::fd::FromRawFd;
    unsafe extern "C" {
        fn lili_temporary(dir: *const std::ffi::c_char, cap: u64) -> i32;
    }
    let path = std::ffi::CString::new(dir).ok()?;
    // SAFETY: the path lives through the call. The returned descriptor is owned here.
    let fd = unsafe { lili_temporary(path.as_ptr(), cap) };
    (fd >= 0).then(|| unsafe { File::from_raw_fd(fd) })
}

#[cfg(not(target_env = "ohos"))]
fn temporary(dir: &str, _: u64) -> Option<File> {
    use std::os::unix::fs::OpenOptionsExt;
    let path = std::path::Path::new(dir).join(format!("lili-{:?}", std::thread::current().id()));
    let f = File::options()
        .read(true)
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&path)
        .ok()?;
    std::fs::remove_file(path).ok()?;
    Some(f)
}

impl Reserve {
    pub fn observe(&mut self, pos: u64, data: &[u8], total: u64) {
        if self.dir.is_empty() || total <= pos {
            return;
        }
        self.total = total;
        self.cursor = total.min(pos + data.len() as u64);
        if self.segments.is_empty()
            && self.index_start >= pos
            && self.index_end <= self.cursor
            && self.index_end > self.index_start
        {
            let slice = &data[(self.index_start - pos) as usize..(self.index_end - pos) as usize];
            self.segments = index(slice, self.index_start, total).unwrap_or_default();
        }
    }

    pub fn read(&mut self, pos: u64, out: &mut [u8]) -> usize {
        if pos < self.first || pos >= self.end {
            return 0;
        }
        let Some(f) = &self.file else { return 0 };
        let len = out.len().min((self.end - pos) as usize);
        let at = pos % self.cap;
        let n = len.min((self.cap - at) as usize);
        if f.read_exact_at(&mut out[..n], at).is_err()
            || f.read_exact_at(&mut out[n..len], 0).is_err()
        {
            self.disabled = true;
            self.file = None;
            return 0;
        }
        self.cursor = pos + len as u64;
        len
    }

    pub fn total(&self) -> u64 {
        self.total
    }

    // Count only complete indexed segments. The consumer intersects audio
    // and video and checks that native playback reaches the first segment.
    fn report(&self, session: &Session, name: &str) {
        let start = self.segments.partition_point(|s| s.end_byte < self.first);
        let end = self.segments.partition_point(|s| s.end_byte <= self.end);
        let span = if end > start + 1 && self.file.is_some() {
            Some((self.segments[start].end_ms, self.segments[end - 1].end_ms))
        } else {
            None
        };
        if let Some(track) = session.tracks.lock().unwrap().get_mut(name) {
            track.disk = span;
        }
    }

    // Yield to queued player reads between bounded upstream requests.
    pub fn fill(
        &mut self,
        session: &Session,
        name: &str,
        fetch: impl FnOnce(u64, &mut [u8]) -> u64,
    ) -> bool {
        let w = *session.window.lock().unwrap();
        if self.disabled
            || w.offline
            || w.target == 0
            || self.cursor <= self.index_end
            || (name != "a" && w.low != (name == "v"))
            || session.closed.load(Ordering::Acquire)
        {
            return false;
        }
        let count = self
            .segments
            .partition_point(|s| s.end_ms <= w.position + w.target);
        let limit = if name == "mp4" && w.duration > 0 {
            // Progressive MP4 has no SIDX. Use the file average only as a
            // byte budget, never as a claim of continuous playable coverage.
            ((w.position + w.target).min(w.duration) as u128 * self.total as u128
                / w.duration as u128) as u64
        } else if count > 0 {
            self.segments[count - 1].end_byte
        } else {
            return false;
        };
        if self.cursor < self.first || self.cursor > self.end {
            self.first = self.cursor;
            self.end = self.cursor;
            self.report(session, name);
        }
        if self.end >= limit {
            return false;
        }
        if self.file.is_none() {
            // 120s at 8 Mbit/s video or 512 kbit/s audio, rounded to MiB.
            self.cap = if name == "a" { 8 } else { 116 } * 1024 * 1024;
            self.file = temporary(&self.dir, self.cap);
            if self.file.is_none() {
                self.disabled = true;
                return false;
            }
        }
        let at = self.end % self.cap;
        let len = (limit - self.end)
            .min(self.cap - at)
            .min(256 * 1024)
            .min((self.cursor + self.cap).saturating_sub(self.end));
        if len == 0 {
            return false;
        }
        let mut bytes = vec![0; len as usize];
        if fetch(self.end, &mut bytes) != self.total {
            // Do not retry speculative failures until demand advances.
            self.cursor = 0;
            return false;
        }
        let current = *session.window.lock().unwrap();
        if current.target == 0
            || current.low != w.low
            || current.offline
            || session.closed.load(Ordering::Acquire)
        {
            return false;
        }
        if self
            .file
            .as_ref()
            .unwrap()
            .write_all_at(&bytes, at)
            .is_err()
        {
            self.disabled = true;
            self.file = None;
            return false;
        }
        self.end += len;
        self.first = self.first.max(self.end.saturating_sub(self.cap));
        self.report(session, name);
        session.prefetched.fetch_add(len, Ordering::Relaxed);
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn sidx_rejects_nested_overflow_and_truncation() {
        let mut bytes: Vec<_> = [44u32, 0x73696478, 0, 1, 1000, 0, 0, 1, 200, 4000, 0]
            .into_iter()
            .flat_map(u32::to_be_bytes)
            .collect();
        let map = index(&bytes, 100, 344).unwrap();
        assert_eq!((map[0].end_ms, map[0].end_byte), (4000, 344));
        assert!(index(&bytes, 100, 343).is_none());
        assert!(index(&bytes[..41], 100, 344).is_none());
        bytes[32] = 128;
        assert!(index(&bytes, 100, u64::MAX).is_none());
    }
    #[test]
    fn bounded_disk_read_survives_offline_without_duplicate_fetch() {
        let session = Session::default();
        let mut reserve = Reserve {
            dir: std::env::temp_dir().to_string_lossy().into_owned(),
            cursor: 10,
            total: 40,
            segments: vec![Segment {
                end_ms: 60000,
                end_byte: 30,
            }],
            ..Default::default()
        };
        assert!(!reserve.fill(&session, "hd", |_, _| panic!()));
        session.window.lock().unwrap().target = 60000;
        assert!(reserve.fill(&session, "hd", |pos, b| {
            assert_eq!(pos, 10);
            b.fill(9);
            40
        }));
        assert!(!reserve.fill(&session, "hd", |_, _| panic!()));
        session.window.lock().unwrap().offline = true;
        let mut b = [0; 30];
        assert_eq!(reserve.read(11, &mut b), 19);
        assert_eq!(b[..19], [9; 19]);
        assert_eq!(reserve.read(31, &mut b), 0);
        assert!(!reserve.fill(&session, "hd", |_, _| panic!()));
    }

    #[test]
    fn progressive_rollover_seek_and_full_disk() {
        let session = Session::default();
        let dir = std::env::temp_dir().to_string_lossy().into_owned();
        let mut disk = Reserve {
            file: temporary(&dir, 8),
            cap: 8,
            cursor: 6,
            total: 100,
            ..Default::default()
        };
        *session.window.lock().unwrap() = Window {
            target: 60000,
            duration: 100000,
            ..Default::default()
        };
        let fetch = |pos: u64, b: &mut [u8]| {
            for (i, v) in b.iter_mut().enumerate() {
                *v = pos as u8 + i as u8;
            }
            100
        };
        assert!(disk.fill(&session, "mp4", fetch));
        assert!(disk.fill(&session, "mp4", fetch));
        assert!(!disk.fill(&session, "mp4", fetch));
        let mut bytes = [0; 8];
        assert_eq!(disk.read(6, &mut bytes), 8);
        assert_eq!(bytes, [6, 7, 8, 9, 10, 11, 12, 13]);
        disk.observe(45, &[0; 10], 100);
        assert!(disk.fill(&session, "mp4", fetch));
        assert_eq!(disk.read(6, &mut bytes), 0);
        let mut unavailable = Reserve {
            dir: format!("{dir}/missing/cache"),
            cursor: 4,
            total: 100,
            ..Default::default()
        };
        assert!(!unavailable.fill(&session, "mp4", |_, _| panic!()));
        assert!(unavailable.disabled);
        assert_eq!(unavailable.read(4, &mut bytes), 0);
    }

    #[test]
    fn seek_and_pause_cancel_pending_write() {
        let session = Session::default();
        let mut disk = Reserve {
            dir: std::env::temp_dir().to_string_lossy().into_owned(),
            cursor: 10,
            total: 90,
            ..Default::default()
        };
        *session.window.lock().unwrap() = Window {
            target: 60000,
            duration: 90000,
            ..Default::default()
        };
        assert!(!disk.fill(&session, "mp4", |_, _| {
            session.window.lock().unwrap().target = 0;
            90
        }));
        assert_eq!(disk.read(10, &mut [0; 8]), 0);
        assert_eq!(session.prefetched.load(Ordering::Relaxed), 0);
    }
}
