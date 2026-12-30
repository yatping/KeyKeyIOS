//! End-to-end smoke test: boots the real engine against the pinned upstream data
//! (`Vendor/KeyKeyMac/{Databases,DataTables}`) and types a few keys.
//!
//! Run with `cargo test --release -- --nocapture` to see the transcript.

use keykey_engine::engine::{EngineRuntime, EngineSession, StepSnapshot};
use std::path::PathBuf;

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../Vendor/KeyKeyMac")
}

fn boot(tag: &str) -> (EngineRuntime, EngineSession) {
    let user = std::env::temp_dir().join(format!("keykeyios-smoke-{}-{}", tag, std::process::id()));
    let _ = std::fs::remove_dir_all(&user);
    std::fs::create_dir_all(&user).unwrap();
    let mut rt = EngineRuntime::initialize(data_dir(), user, "zh-HK".to_string())
        .expect("engine runtime should initialize from vendored data");
    let mut s = EngineSession::new();
    s.activate(&mut rt);
    (rt, s)
}

fn type_keys(rt: &mut EngineRuntime, s: &mut EngineSession, keys: &str) -> StepSnapshot {
    let mut last = StepSnapshot::default();
    for ch in keys.chars() {
        last = s.handle_ov_key(rt, ch as u32, 0, "");
    }
    last
}

#[test]
fn lists_input_methods() {
    let (rt, _s) = boot("ims");
    let ims = rt.available_input_methods();
    for im in &ims {
        println!("IM {:<28} {} suppressed={}", im.identifier, im.localized_name, im.suppressed);
    }
    println!("primary={} db={} mmap={} unigrams={} bigrams={}",
        rt.primary_input_method(), rt.database_version(), rt.is_mmap_active(),
        rt.unigram_count(), rt.bigram_count());
    assert!(ims.iter().any(|i| i.identifier == "SmartCantonese"));
    assert!(rt.is_mmap_active(), "lexicon must be memory-mapped, not heap-loaded");
}

#[test]
fn smart_cantonese_composes_nei_hou() {
    let (mut rt, mut s) = boot("canto");
    assert!(rt.set_primary_input_method("SmartCantonese"));
    let snap = type_keys(&mut rt, &mut s, "neihou");
    println!("composing={:?} visible={} cands={:?} all={}", snap.composing_text,
        snap.candidate_visible, snap.candidates, snap.all_candidates.len());
    let snap = s.handle_ov_key(&mut rt, 32, 0, "");
    println!("after space: committed={:?} composing={:?} visible={} cands={:?} all={} keys={:?}",
        snap.committed_text, snap.composing_text, snap.candidate_visible, snap.candidates,
        snap.all_candidates.len(), snap.selection_keys);
    let snap2 = s.handle_ov_key(&mut rt, 13, 0, "");
    println!("after return: committed={:?} composing={:?}", snap2.committed_text, snap2.composing_text);
    let all = format!("{}{}{}", snap.committed_text, snap.composing_text, snap2.committed_text);
    assert!(all.contains("你好"), "expected 你好, got {all:?}");
}

#[test]
fn every_builtin_im_accepts_keys() {
    let (mut rt, mut s) = boot("all");
    for im in rt.available_input_methods() {
        assert!(rt.set_primary_input_method(&im.identifier), "{}", im.identifier);
        s.clear();
        let snap = type_keys(&mut rt, &mut s, "abc");
        println!("{:<28} composing={:?} visible={} cands={:?}", im.identifier,
            snap.composing_text, snap.candidate_visible,
            snap.candidates.iter().take(6).collect::<Vec<_>>());
        s.handle_ov_key(&mut rt, 27, 0, "");
        s.clear();
    }
}

/// Memory probe used by `Scripts/measure-memory.sh`: boots one input method
/// (`KK_PROBE_IM`), types `KK_PROBE_KEYS`, and exits so `/usr/bin/time -l`
/// reports that method's peak footprint in isolation.
#[test]
#[ignore]
fn probe_single_im() {
    let im = std::env::var("KK_PROBE_IM").unwrap_or_else(|_| "SmartCantonese".into());
    let keys = std::env::var("KK_PROBE_KEYS").unwrap_or_else(|_| "neihou".into());
    let (mut rt, mut s) = boot("probe");
    assert!(rt.set_primary_input_method(&im));
    s.clear();
    let snap = type_keys(&mut rt, &mut s, &keys);
    println!("{im}: composing={:?} all={}", snap.composing_text, snap.all_candidates.len());
}
