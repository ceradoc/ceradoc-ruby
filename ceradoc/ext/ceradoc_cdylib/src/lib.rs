//! Vendored cdylib twin of ceradoc-rs's C ABI (the FFI fallback tier).
//! Lives in the gem's ext workspace so the cross-gem build matrix can
//! compile it per platform triple: linking the rlib publishes the
//! `#[no_mangle] ceradoc_*` exports.
//!
//! The HTML and Mirror lanes (ceradoc/ceradoc-rs#31) have no engine C ABI
//! exports yet; their engine surfaces are stateless (HTML goes straight
//! through moxml-rs + leptris-rs, the Mirror projection takes a CoreModel
//! JSON), so the FFI fallback tier exposes them here with the same
//! handle-in/string-out contract as the other engine exports.

use std::panic::{catch_unwind, AssertUnwindSafe};
use std::ptr;

use serde_json::Value;

// Force the dependency into the link even under aggressive stripping.
#[allow(unused_imports)]
use ceradoc::capi::{
    ceradoc_adoc_from_core, ceradoc_adoc_to_core, ceradoc_adoc_transform_value,
    ceradoc_compile_artifact, ceradoc_engine_convert_asciidoc_to_markdown, ceradoc_engine_count,
    ceradoc_engine_free, ceradoc_engine_inflate, ceradoc_engine_new, ceradoc_engine_parse_document,
    ceradoc_engine_parse_shape, ceradoc_engine_parse_to_core, ceradoc_engine_parse_to_core_rich,
    ceradoc_engine_serialize_core_to_adoc, ceradoc_engine_to_adoc, ceradoc_last_error,
    ceradoc_md_from_core, ceradoc_md_to_core, ceradoc_needs_provides, ceradoc_node_needs_provides,
    ceradoc_parse_markdown, ceradoc_serialize_markdown_model, ceradoc_string_free,
};

fn parse_input(ptr: *const u8, len: usize) -> Result<String, String> {
    if len == 0 {
        return Ok(String::new());
    }
    if ptr.is_null() {
        return Err("null input pointer".to_string());
    }
    let bytes = unsafe { std::slice::from_raw_parts(ptr, len) };
    std::str::from_utf8(bytes)
        .map(str::to_string)
        .map_err(|e| format!("input is not UTF-8: {e}"))
}

fn output_buffer(text: String, out_len: *mut usize) -> *mut u8 {
    let boxed = text.into_bytes().into_boxed_slice();
    let len = boxed.len();
    unsafe {
        if !out_len.is_null() {
            *out_len = len;
        }
    }
    Box::into_raw(boxed) as *mut u8
}

fn guard(out_len: *mut usize, func: impl FnOnce() -> Result<String, String>) -> *mut u8 {
    if !out_len.is_null() {
        unsafe {
            *out_len = 0;
        }
    }
    match catch_unwind(AssertUnwindSafe(func)) {
        Ok(Ok(text)) => output_buffer(text, out_len),
        Ok(Err(_)) | Err(_) => ptr::null_mut(),
    }
}

/// Parse HTML straight to CoreModel hub JSON through moxml-rs + leptris-rs.
#[cfg(not(target_os = "windows"))]
#[no_mangle]
pub extern "C" fn ceradoc_engine_parse_html_to_core(
    _handle: u64,
    input_ptr: *const u8,
    input_len: usize,
    out_len: *mut usize,
) -> *mut u8 {
    guard(out_len, || {
        let input = parse_input(input_ptr, input_len)?;
        let value = ceradoc::html::html_to_core(&input)?;
        serde_json::to_string(&value).map_err(|e| format!("json: {e}"))
    })
}

/// Serialize CoreModel hub JSON to HTML through moxml-rs + leptris-rs.
#[cfg(not(target_os = "windows"))]
#[no_mangle]
pub extern "C" fn ceradoc_engine_core_to_html(
    _handle: u64,
    core_ptr: *const u8,
    core_len: usize,
    out_len: *mut usize,
) -> *mut u8 {
    guard(out_len, || {
        let text = parse_input(core_ptr, core_len)?;
        let core: Value = serde_json::from_str(&text).map_err(|e| format!("core json: {e}"))?;
        ceradoc::html::core_to_html(&core)
    })
}

/// Project CoreModel hub JSON to the Mirror node wire JSON.
#[no_mangle]
pub extern "C" fn ceradoc_engine_core_to_mirror(
    _handle: u64,
    core_ptr: *const u8,
    core_len: usize,
    out_len: *mut usize,
) -> *mut u8 {
    guard(out_len, || {
        let text = parse_input(core_ptr, core_len)?;
        let core: Value = serde_json::from_str(&text).map_err(|e| format!("core json: {e}"))?;
        let value = ceradoc::mirror::core_to_mirror(&core)?;
        serde_json::to_string(&value).map_err(|e| format!("json: {e}"))
    })
}
