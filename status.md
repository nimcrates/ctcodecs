# ctcodecs

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

Port of the Rust [ct-codecs](https://github.com/jedisct1/rust-ct-codecs) crate
(Base64 + Hex codecs) to Nimony. The branchless character-translation
arithmetic is ported verbatim; tests use the RFC 4648 vectors plus the
crate's own test-suite cases.

Deviations from the Rust crate:

- The "constant time" property is not meaningful in this port (no adversary
  model, different compiler/codegen); the branchless routines are kept for
  fidelity, not for a timing guarantee.
- Rust's `Result<T, Error>` API becomes bool-returning decode procs that
  write into a `var string` out-buffer.
- The `ignore` (skip-characters) decoder option is not ported; decoders are
  strict.
- `hexEncode` gained an `upper = true` option; the crate emits lowercase
  only.
- Base32 is not ported (out of the assigned scope).
- `verify` (constant-time-ish equality) is ported as a plain function.
