# ctcodecs — constant-time codecs for Nimony

![CI](https://github.com/NimCrates/ctcodecs/actions/workflows/ci.yml/badge.svg)

A **Nimony** port of the Rust [`ct-codecs`](https://crates.io/crates/ct-codecs) crate. Built for **Nimony 6.0.0**
(commit `a02d1c5c4`, 2026-12-29). See [status.md](status.md) for what is ported and how it differs.

## Installation

```sh
nimble install https://github.com/NimCrates/ctcodecs
# or, inside an Atlas workspace
atlas use https://github.com/NimCrates/ctcodecs
```

Then add the package to Nimony's search path: `nimony c -p:"$(nimble path ctcodecs)" app.nim`
(repeat `-p:` for each dependency).

## Dependencies

None.

## Development

```sh
nimble typecheck   # nimony check
nimble test        # test suite
nimble doctest     # run the examples below
nimble docs        # HTML docs in docs/
```

A port of the Rust `ct-codecs` crate (jedisct1/rust-ct-codecs): Base64
(standard and URL-safe alphabets, padding on or off) and hexadecimal
encoding/decoding, built on the crate's branchless, arithmetic
"constant-time" character translation routines. Decoding is strict —
invalid characters, wrong padding, non-canonical trailing bits and
trailing garbage are all rejected — and `verify` provides the crate's
constant-time-style equality check.

## Import

Each example imports what it needs — typically `import std/[syncio, assertions]`
for `echo`/`assert` plus `import ctcodecs`. Every ```nim block in this file is a
complete, runnable program; `nimble doctest` compiles and runs them all.

## API

| Symbol | Kind | Description |
|---|---|---|
| `base64Encode(s; urlSafe = false; pad = true): string` | proc | Encode to Base64 (RFC 4648 standard alphabet by default) |
| `base64Decode(s; outBuf: var string; urlSafe = false; pad = true): bool` | proc | Strict decode into `outBuf` (replaced); false on any invalid input |
| `base64EncodedLen(binLen: int; pad = true): int` | func | Length of the Base64 encoding of `binLen` bytes |
| `hexEncode(s; upper = false): string` | proc | Encode to lowercase (or uppercase) hexadecimal |
| `hexDecode(s; outBuf: var string): bool` | proc | Decode hex (both cases) into `outBuf`; false on bad input or odd length |
| `verify(x, y: string): bool` | proc | The crate's constant-time-style string equality |

## Example 1 — Base64 encode and decode

```nim
import std/[syncio, assertions]
import ctcodecs

# RFC 4648 test vectors: the reference answers for any Base64 codec.
assert base64Encode("") == ""
assert base64Encode("f") == "Zg=="
assert base64Encode("fo") == "Zm8="
assert base64Encode("foo") == "Zm9v"
assert base64Encode("foob") == "Zm9vYg=="
assert base64Encode("fooba") == "Zm9vYmE="
assert base64Encode("foobar") == "Zm9vYmFy"
echo "base64Encode(\"foo\") = " & base64Encode("foo")
# base64Encode("foo") = Zm9v

# Decoding is the inverse; outBuf is replaced with the raw bytes.
var outBuf = ""
assert base64Decode("Zm9vYmFy", outBuf)
assert outBuf == "foobar"
echo "base64Decode(\"Zm9vYmFy\") = " & outBuf
# base64Decode("Zm9vYmFy") = foobar

# The crate's doc example:
assert base64Encode("Hello, world!") == "SGVsbG8sIHdvcmxkIQ=="
assert base64Decode("SGVsbG8sIHdvcmxkIQ==", outBuf)
assert outBuf == "Hello, world!"
echo "base64 example OK"
```

## Example 2 — URL-safe alphabet and unpadded output

```nim
import std/[syncio, assertions]
import ctcodecs

# Bytes that would produce '+' and '/' in the standard alphabet
# (251, 239, 190, 222) map to '-' and '_' when urlSafe is set:
let binaryData = "\xfb\xef\xbe\xde"
assert base64Encode(binaryData) == "++++3g=="
assert base64Encode(binaryData, urlSafe = true) == "----3g=="

# pad = false omits the '=' padding (for use in URLs without %XX escapes):
assert base64Encode(binaryData, urlSafe = true, pad = false) == "----3g"

# Decode accepts the matching alphabet/padding combination only:
var buf = ""
assert base64Decode("----3g==", buf, urlSafe = true)
assert buf == binaryData
assert base64Decode("----3g", buf, urlSafe = true, pad = false)
assert buf == binaryData

# '+'/'/' are invalid in the URL-safe alphabet and vice versa:
assert not base64Decode("++//", buf, urlSafe = true)
assert not base64Decode("----", buf)
echo "URL-safe example OK"
```

## Example 3 — hexadecimal

```nim
import std/[syncio, assertions]
import ctcodecs

# RFC 4648 base16 vectors (the crate emits lowercase):
assert hexEncode("f") == "66"
assert hexEncode("foo") == "666f6f"
assert hexEncode("foobar") == "666f6f626172"
assert hexEncode("Hello") == "48656c6c6f"
echo "hexEncode(\"Hello\") = " & hexEncode("Hello")
# hexEncode("Hello") = 48656c6c6f

# upper = true is a Nimony-side extension for uppercase output:
assert hexEncode("\x0B", true) == "0B"
assert hexEncode("\x0B") == "0b"

# hexDecode accepts both cases and replaces outBuf:
var buf = ""
assert hexDecode("48656C6C6F", buf)
assert buf == "Hello"
assert hexDecode("0b", buf) and buf == "\x0B"

# Strictness: odd length and non-hex characters are rejected:
assert not hexDecode("0", buf)   # odd length
assert not hexDecode("zz", buf)   # invalid characters
assert not hexDecode("0g", buf)
echo "hex example OK"
```

## Example 4 — strict decode failures and constant-time verify

```nim
import std/[syncio, assertions]
import ctcodecs

var buf = ""

# Missing padding is an error when padding is expected (the crate's
# InvalidInput conditions), but fine when pad = false:
assert not base64Decode("AA", buf)
assert base64Decode("AA", buf, pad = false)
assert buf == "\x00"

# Non-canonical trailing bits are rejected ("AB" carries bits that
# a canonical encoder would never emit):
assert not base64Decode("AB==", buf)
assert not base64Decode("AB", buf, pad = false)

# Trailing garbage and invalid characters:
assert not base64Decode("Zm9v!!", buf)
assert not base64Decode("Zm9vYmFy ", buf)

# verify: the crate's constant-time-style equality — true only for
# byte-for-byte equal inputs of the same length.
assert verify("", "")
assert verify("abc", "abc")
assert not verify("abc", "abd")
assert not verify("abc", "ab")
echo "verify(\"abc\", \"abc\") = " & $verify("abc", "abc")
# verify("abc", "abc") = true
echo "failure and verify example OK"
```

## Notes

- `base64Decode`/`hexDecode` return `bool` and take the output buffer as a
  `var string` (the Rust crate writes into a caller-provided buffer and
  returns `Result`); the buffer is always replaced, even on failure.
- The branchless `eqMask`/`gtMask` helpers of the crate are private to the
  module; the public surface is the six procs above.
- See [status.md](status.md) for the full deviation list.

## Credits and license

Ported from [`ct-codecs`](https://crates.io/crates/ct-codecs); credit for the design belongs to its authors. The Nim port is by Ghazali.
License: `MIT`. See [LICENSE](LICENSE).
