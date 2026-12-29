mod clock;
mod dash;
mod dm;
mod prefix;
mod relay_stats;
mod rendition;
mod reserve;
use std::{
    cell::RefCell,
    ffi::{CString, c_char},
    time::Instant,
};
thread_local! { static TIMER:RefCell<clock::Clock> = RefCell::default(); }

// The single foreground player calls from its UI thread. Negative positions start a new timeline.
#[unsafe(no_mangle)]
pub extern "C" fn lili_clock(ms: f64, playing: bool, rate: f64) -> f64 {
    TIMER.with_borrow_mut(|clock| {
        if ms < 0. {
            clock.reset();
            return 0.;
        }
        let t = Instant::now();
        clock.observe(ms / 1000., playing, rate, t);
        clock.position(t).map_or(ms, |p| p.0 * 1000.)
    })
}

/// # Safety
/// The caller owns a readable, nonempty buffer for the duration of this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lili_parse(ptr: *const u8, len: usize, manifest: bool) -> *mut c_char {
    let data = unsafe { std::slice::from_raw_parts(ptr, len) };
    let out = if manifest {
        dash::open(data)
    } else {
        dm::decode(data)
    };
    out.and_then(|s| CString::new(s).ok())
        .map_or(std::ptr::null_mut(), CString::into_raw)
}

/// # Safety
/// Pass only a non-null pointer returned by lili_parse, exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lili_free(ptr: *mut c_char) {
    drop(unsafe { CString::from_raw(ptr) });
}
