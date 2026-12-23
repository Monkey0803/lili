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
    pub hits: AtomicU32,
    pub tracks: Mutex<HashMap<String, Track>>,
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

pub fn close(port: u16) -> Option<u32> {
    let session = LIVE.lock().ok()?.remove(&port)?;
    session.closed.store(true, Ordering::Release);
    Some(session.hits.load(Ordering::Relaxed))
}

#[unsafe(no_mangle)]
pub extern "C" fn lili_stats(port: u16) -> *mut c_char {
    let session = LIVE.lock().unwrap().get(&port).cloned();
    let Some(session) = session else {
        return std::ptr::null_mut();
    };
    let mut summary = json!({});
    for (name, t) in session.tracks.lock().unwrap().iter() {
        summary[name] = json!({
            "total":t.total,"pending":t.pending,"startTransferRaw":t.first_block.map(|x|x.0),"firstBlockMs":t.first_block.map(|x|x.1),"lastFailure":t.failure,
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
