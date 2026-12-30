//! iOS build shim for the KeyKey engine.
//!
//! The engine itself is **not** forked: every module below is compiled directly,
//! byte for byte, from the pinned `Vendor/KeyKeyMac` submodule
//! (<https://github.com/keithligh/KeyKeyMac>, MIT, created by Keith Li).
//!
//! Upstream gates its Apple platform layer (`macos_ffi.rs`: system `libsqlite3`,
//! POSIX `mmap`, CoreFoundation) behind `#[cfg(target_os = "macos")]`. Those APIs
//! are equally available on iOS, so this crate root re-declares the module tree
//! with that one gate widened to every Apple target. Nothing else changes.

#![allow(clippy::all)]

#[path = "../../Vendor/KeyKeyMac/EngineRust/src/atomic_io.rs"]
pub mod atomic_io;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/cantonese.rs"]
pub mod cantonese;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/cin.rs"]
pub mod cin;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/engine.rs"]
pub mod engine;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/ffi.rs"]
pub mod ffi;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/hkscs.rs"]
pub mod hkscs;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/klm.rs"]
pub mod klm;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/mandarin.rs"]
pub mod mandarin;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/pinyin.rs"]
pub mod pinyin;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/plist.rs"]
pub mod plist;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/tc2sc.rs"]
pub mod tc2sc;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/user_db.rs"]
pub mod user_db;
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/viterbi.rs"]
pub mod viterbi;

#[cfg(target_vendor = "apple")]
#[path = "../../Vendor/KeyKeyMac/EngineRust/src/macos_ffi.rs"]
pub mod macos_ffi;
#[cfg(target_vendor = "apple")]
pub use macos_ffi as win_ffi;

#[cfg(not(target_vendor = "apple"))]
compile_error!("keykey_engine_ios only targets Apple platforms; build upstream KeyKeyWin/KeyKeyLinux instead.");
