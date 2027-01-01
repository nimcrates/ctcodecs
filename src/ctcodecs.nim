## ctcodecs — a port of the Rust `ct-codecs` crate (jedisct1/rust-ct-codecs)
## to Nimony.
##
## Provides Base64 (standard and URL-safe alphabets, padding on/off) and
## hexadecimal codecs. The branchless, arithmetic "constant-time" character
## translation routines of the Rust crate are ported verbatim (see
## `eqMask`/`gtMask` and friends below).
##
## API shape:
## - `base64Encode*(s; urlSafe=false; pad=true): string`
## - `base64Decode*(s; outBuf: var string; urlSafe=false; pad=true): bool`
##   (false on bad length, non-canonical input or bad chars/padding)
## - `hexEncode*(s; upper=false): string`, `hexDecode*(s; outBuf): bool`
## - `verify*(x, y: string): bool` — the crate's constant-time-ish equality.

# ---------------------------------------------------------------------------
# Branchless comparison masks (port of Base64Impl::_eq/_gt/_lt/_ge/_le).
# Each returns 0xFF when the relation holds, 0x00 otherwise.
# ---------------------------------------------------------------------------

func eqMask(x, y: uint8): uint8 {.inline.} =
  let d = uint16(x) xor uint16(y)
  result = (uint8((0'u16 - d) shr 8)) xor 0xFF'u8

func gtMask(x, y: uint8): uint8 {.inline.} =
  ## 0xFF when x > y.
  result = uint8((uint16(y) - uint16(x)) shr 8)

func ltMask(x, y: uint8): uint8 {.inline.} =
  ## 0xFF when x < y.
  result = gtMask(y, x)

func geMask(x, y: uint8): uint8 {.inline.} =
  ## 0xFF when x >= y.
  result = gtMask(y, x) xor 0xFF'u8

func leMask(x, y: uint8): uint8 {.inline.} =
  ## 0xFF when x <= y.
  result = geMask(y, x)

# ---------------------------------------------------------------------------
# Base64
# ---------------------------------------------------------------------------

func b64ValueToChar(x: uint8; urlSafe: bool): uint8 {.inline.} =
  ## Port of `b64_byte_to_char` / `b64_byte_to_urlsafe_char`.
  let plusOrMinus = if urlSafe: 45'u8 else: 43'u8 # '-' vs '+'
  let slashOrUnderscore = if urlSafe: 95'u8 else: 47'u8 # '_' vs '/'
  result = (ltMask(x, 26) and (x + 65'u8)) or
      ((geMask(x, 26) and ltMask(x, 52)) and (x + 71'u8)) or
      ((geMask(x, 52) and ltMask(x, 62)) and (x - 4'u8)) or
      (eqMask(x, 62) and plusOrMinus) or
      (eqMask(x, 63) and slashOrUnderscore)

func b64CharToValue(c: uint8; urlSafe: bool): uint8 {.inline.} =
  ## Port of `b64_char_to_byte` / `b64_urlsafe_char_to_byte`; the result is
  ## 0xFF when `c` is not in the selected alphabet. Only 'A' legitimately
  ## maps to the value 0; any other character producing 0 is marked invalid.
  let plusOrMinus = if urlSafe: 45'u8 else: 43'u8
  let slashOrUnderscore = if urlSafe: 95'u8 else: 47'u8
  let x = ((geMask(c, 65) and leMask(c, 90)) and (c - 65'u8)) or
      ((geMask(c, 97) and leMask(c, 122)) and (c - 71'u8)) or
      ((geMask(c, 48) and leMask(c, 57)) and (c + 4'u8)) or
      (eqMask(c, plusOrMinus) and 62'u8) or
      (eqMask(c, slashOrUnderscore) and 63'u8)
  result = x or (eqMask(x, 0) and (eqMask(c, 65) xor 0xFF'u8))

func base64EncodedLen*(binLen: int; pad: bool = true): int =
  ## Length of the Base64 encoding of `binLen` bytes (port of `encoded_len`).
  result = 0
  let nibbles = binLen div 3
  let remainder = binLen - nibbles * 3
  result = nibbles * 4
  if remainder != 0:
    if pad:
      result += 4
    else:
      result += 2 + (remainder shr 1)

proc base64Encode*(s: string; urlSafe: bool = false; pad: bool = true): string =
  ## Encode `s` as Base64. With the defaults this is RFC 4648 standard Base64
  ## with padding; `urlSafe` selects the URL-safe alphabet ('-' and '_') and
  ## `pad=false` omits the '=' padding.
  let n = s.len
  let b64Len = base64EncodedLen(n, pad)
  result = newString(b64Len)
  var acc: uint16 = 0
  var accLen = 0
  var pos = 0
  for i in 0 ..< n:
    acc = (acc shl 8) + uint16(ord(s[i]))
    accLen += 8
    while accLen >= 6:
      accLen -= 6
      let v = uint8((acc shr accLen) and 0x3F'u16)
      result[pos] = chr(int(b64ValueToChar(v, urlSafe)))
      pos += 1
  if accLen > 0:
    let v = uint8((acc shl (6 - accLen)) and 0x3F'u16)
    result[pos] = chr(int(b64ValueToChar(v, urlSafe)))
    pos += 1
  while pos < b64Len:
    result[pos] = '='
    pos += 1

proc base64Decode*(s: string; outBuf: var string; urlSafe: bool = false;
                   pad: bool = true): bool =
  ## Decode strict, canonical Base64 into `outBuf` (which is replaced).
  ## Returns false on invalid characters, wrong padding, non-canonical
  ## trailing bits or trailing garbage — mirroring the Rust crate's
  ## `Error::InvalidInput` conditions.
  result = true
  let n = s.len
  outBuf.setLen(n)
  var acc: uint16 = 0
  var accLen = 0
  var binPos = 0
  var prematureEnd = -1
  var i = 0
  while i < n:
    let c = uint8(ord(s[i]))
    let d = b64CharToValue(c, urlSafe)
    if d == 0xFF'u8:
      prematureEnd = i
      break
    acc = (acc shl 6) + d
    accLen += 6
    if accLen >= 8:
      accLen -= 8
      if binPos >= n:
        return false
      outBuf[binPos] = cast[char](cast[uint8](acc shr accLen))
      binPos += 1
    i += 1
  # Non-canonical trailing bits (e.g. "AB==") are rejected.
  if accLen > 4 or (acc and ((1'u16 shl accLen) - 1'u16)) != 0'u16:
    return false
  let paddingLen = accLen div 2
  if prematureEnd >= 0:
    var rest = prematureEnd
    if pad:
      # Consume exactly `paddingLen` '=' characters.
      var k = paddingLen
      while k > 0:
        if rest >= n:
          return false
        if s[rest] != '=':
          return false
        rest += 1
        k -= 1
    if rest < n:
      return false
  else:
    if pad and paddingLen != 0:
      return false
  outBuf.setLen(binPos)
  result = true

# ---------------------------------------------------------------------------
# Hexadecimal
# ---------------------------------------------------------------------------

func hexNibble(n: uint16; upper: bool): uint8 {.inline.} =
  ## Port of the crate's branchless nibble-to-digit: for n < 10 yields
  ## '0'+n, otherwise 'a'+n-10 (or 'A'+n-10 when `upper`).
  let base = if upper: 55'u16 else: 87'u16
  let mask = if upper: 0xFFF9'u16 else: 0xFFD9'u16 # ~6 / ~38 (as u16)
  result = cast[uint8]((base + n + (((n - 10'u16) shr 8) and mask)) and 0xFF'u16)

proc hexEncode*(s: string; upper: bool = false): string =
  ## Encode `s` as hexadecimal. The Rust crate emits lowercase only;
  ## `upper=true` is a Nimony-side extension (status.md deviation).
  let n = s.len
  result = newString(2 * n)
  for i in 0 ..< n:
    let v = uint16(ord(s[i]))
    let hi = hexNibble(v shr 4, upper)
    let lo = hexNibble(v and 0xF'u16, upper)
    result[2 * i] = chr(int(hi))
    result[2 * i + 1] = chr(int(lo))

proc hexDecode*(s: string; outBuf: var string): bool =
  ## Decode hexadecimal (both cases accepted) into `outBuf` (which is
  ## replaced). Returns false on invalid characters or odd length.
  result = true
  let n = s.len
  outBuf.setLen(n)
  var binPos = 0
  var state = false # false: expecting the high nibble
  var cAcc: uint8 = 0
  for i in 0 ..< n:
    let c = uint8(ord(s[i]))
    let cNum = c xor 48'u8
    let cNum0 = uint8(((uint16(cNum) - 10'u16) shr 8))
    let cAlpha = (c and 0xDF'u8) - 55'u8
    let cAlpha0 = uint8((((uint16(cAlpha) - 10'u16) xor
        (uint16(cAlpha) - 16'u16)) shr 8))
    if (cNum0 or cAlpha0) == 0'u8:
      return false
    let cVal = (cNum0 and cNum) or (cAlpha0 and cAlpha)
    if binPos >= n:
      return false
    if not state:
      cAcc = cVal shl 4
    else:
      outBuf[binPos] = chr(int(cAcc or cVal))
      binPos += 1
    state = not state
  if state:
    return false
  outBuf.setLen(binPos)
  result = true

# ---------------------------------------------------------------------------
# verify: the crate's constant-time-ish equality check (lib.rs).
# ---------------------------------------------------------------------------

proc verify*(x, y: string): bool =
  ## Constant-time-style comparison from the crate's `verify` free
  ## function: mixes both inputs through a small hash and compares the
  ## digests, then confirms with a straight byte scan.
  if x.len != y.len:
    return false
  var v: uint32 = 0
  var h1: uint32 = 0
  var h2: uint32 = 0
  for i in 0 ..< x.len:
    h1 = h1 xor ((h1 shl 5) + ((h1 shr 2) xor uint32(ord(x[i]))))
    h2 = h2 xor ((h2 shl 5) + ((h2 shr 2) xor uint32(ord(y[i]))))
  v = v or (h1 xor h2)
  for i in 0 ..< x.len:
    v = v or uint32(ord(x[i]) xor ord(y[i]))
  v == 0'u32
