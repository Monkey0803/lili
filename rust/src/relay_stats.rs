use serde_json::json;
use std::collections::HashMap;
use std::ffi::{CString, c_char};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, LazyLock, Mutex};

#[repr(C)]
#[derive(Default, Clone, Copy)]
pub struct RangeReport {
    pub first: u64,
    pub last: u64,
    pub received: u64,
    pub status: u32,
    pub error: u32,
    pub start_transfer_raw: f64,
    pub etag: [[u8; 32]; 4],
}

impl RangeReport {
    pub fn valid(&self, first: u64, len: usize, total: u64) -> bool {
        self.status == 206
            && self.error == 0
            && first == self.first
            && self.last >= first
            && self.last < total
            && self.last - first + 1 == self.received
            && self.received == (total - first).min(len as u64)
    }

    pub fn expired(&self) -> bool {
        matches!(self.status, 401 | 403 | 404 | 410)
    }
}

#[derive(Default)]
pub struct Track {
    pub disk: Option<(u64, u64)>,
    pub pending: Option<(u64, usize, usize)>,
    pub total: u64,
    pub first_block: Option<(f64, u64)>,
    pub failure: Option<(u32, u32, usize)>,
    pub requests: u32,
    pub bytes: u64,
    pub failures: u32,
    pub exhausted: bool,
    pub refresh: bool,
    pub last: RangeReport,
    pub first: u64,
    pub length: usize,
    pub mirror: usize,
    pub elapsed: u64,
}

#[derive(Default)]
pub struct Session {
    pub closed: AtomicBool,
    pub online: std::sync::Condvar,
    pub window: Mutex<crate::reserve::Window>,
    pub prefetched: std::sync::atomic::AtomicU64,
    pub reused: std::sync::atomic::AtomicU64,
    pub hits: AtomicU32,
    pub tracks: Mutex<HashMap<String, Track>>,
}

impl Session {
    // Preserve the local HTTP response while the timeline still advances.
    // Only retry transport failures, never an HTTP rejection or bad range.
    pub fn demand(&self, name: &str, mut fetch: impl FnMut() -> u64) -> u64 {
        while self.wait_online() {
            let before = self.window.lock().unwrap().position;
            let size = fetch();
            if size != 0 {
                return size;
            }
            let after = *self.window.lock().unwrap();
            if after.offline {
                continue;
            }
            if after.position <= before
                || !self
                    .tracks
                    .lock()
                    .unwrap()
                    .get(name)
                    .is_some_and(|t| t.last.error != 0 && t.last.status == 0 && !t.refresh)
            {
                break;
            }
        }
        0
    }

    pub fn wait_online(&self) -> bool {
        let mut state = self.window.lock().unwrap();
        while state.offline && !self.closed.load(Ordering::Acquire) {
            state = self.online.wait(state).unwrap();
        }
        !self.closed.load(Ordering::Acquire)
    }
}

static LIVE: LazyLock<Mutex<HashMap<u16, Arc<Session>>>> = LazyLock::new(Default::default);

pub fn register(port: u16) -> Arc<Session> {
    let session = Arc::new(Session::default());
    LIVE.lock().unwrap().insert(port, session.clone());
    session
}

pub fn retire(port: u16, session: &Arc<Session>) {
    let mut live = LIVE.lock().unwrap();
    if live.get(&port).is_some_and(|s| Arc::ptr_eq(s, session)) {
        live.remove(&port);
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn lili_window(port: u16, position: u32, target: u32, flags: u32, duration: u32) {
    if let Some(session) = LIVE.lock().unwrap().get(&port) {
        *session.window.lock().unwrap() = crate::reserve::Window {
            position: position as u64,
            duration: duration as u64,
            target: target.min(120000) as u64,
            low: flags & 1 != 0,
            offline: flags & 2 != 0,
        };
        session.online.notify_all();
    }
}

pub fn close(port: u16) -> Option<u32> {
    let session = LIVE.lock().ok()?.remove(&port)?;
    let _window = session.window.lock().unwrap();
    session.closed.store(true, Ordering::Release);
    session.online.notify_all();
    Some(session.hits.load(Ordering::Relaxed))
}

#[unsafe(no_mangle)]
pub extern "C" fn lili_stats(port: u16) -> *mut c_char {
    let session = LIVE.lock().unwrap().get(&port).cloned();
    let Some(session) = session else {
        return std::ptr::null_mut();
    };
    let mut summary = json!({"prefetched":session.prefetched.load(Ordering::Relaxed),
        "diskHits":session.reused.load(Ordering::Relaxed)});
    for (name, t) in session.tracks.lock().unwrap().iter() {
        summary[name] = json!({
            "disk":t.disk,"total":t.total,"pending":t.pending,"startTransferRaw":t.first_block.map(|x|x.0),"firstBlockMs":t.first_block.map(|x|x.1),"lastFailure":t.failure,
            "requests":t.requests, "bytes":t.bytes, "errors":t.failures,
            "exhausted":t.exhausted, "refresh":t.refresh, "status":t.last.status,
            "error":t.last.error, "start":t.first, "length":t.length,
            "from":t.last.first, "to":t.last.last, "received":t.last.received,
            "mirror":t.mirror, "ms":t.elapsed
        });
    }
    CString::new(summary.to_string()).unwrap().into_raw()
}

#[test]
fn rejects_wrong_interval_partial_block_and_http_error() {
    let mut r = RangeReport {
        status: 206,
        first: 20,
        last: 23,
        received: 4,
        ..Default::default()
    };
    assert!(r.valid(20, 4, 100));
    assert!(r.valid(20, 8, 24));
    assert!(!r.valid(20, 8, 100));
    assert!(!r.valid(21, 4, 100));
    assert!(!r.valid(20, 4, 23));
    r.status = 200;
    assert!(!r.valid(20, 4, 100));
    r.status = 206;
    r.error = 1;
    assert!(!r.valid(20, 4, 100));
}

#[test]
fn offline_wait_ends_on_reconnect_or_close() {
    for (port, resume) in [(1, true), (2, false)] {
        let session = register(port);
        lili_window(port, 12, 1000, 2, 180000);
        let waiting = session.clone();
        let worker = std::thread::spawn(move || waiting.wait_online());
        if resume {
            lili_window(port, 12, 1000, 0, 180000);
        } else {
            close(port);
        }
        assert_eq!(worker.join().unwrap(), resume);
        retire(port, &session);
    }
}

#[test]
fn retry_only_while_playing_and_only_on_transport_failure() {
    let session = Session::default();
    let mut track = Track::default();
    track.last.error = 1;
    session.tracks.lock().unwrap().insert("mp4".into(), track);
    let mut calls = 0;
    assert_eq!(
        session.demand("mp4", || {
            calls += 1;
            session.window.lock().unwrap().position += 1000;
            if calls == 3 { 900 } else { 0 }
        }),
        900
    );
    assert_eq!(calls, 3);
    assert_eq!(
        session.demand("mp4", || {
            calls += 1;
            0
        }),
        0
    );
    assert_eq!(calls, 4);
    session
        .tracks
        .lock()
        .unwrap()
        .get_mut("mp4")
        .unwrap()
        .last
        .status = 403;
    assert_eq!(
        session.demand("mp4", || {
            session.window.lock().unwrap().position += 1000;
            calls += 1;
            0
        }),
        0
    );
    assert_eq!(calls, 5);
}
