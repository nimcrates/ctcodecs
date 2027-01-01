## Tests for ctcodecs: RFC 4648 vectors plus the ct-codecs crate's own tests
## (from src/base64.rs and src/hex.rs #[cfg(test)] modules and doc examples).
import std/[syncio, assertions]
import ctcodecs

proc bytes(xs: seq[int]): string =
  result = ""
  for x in xs:
    result.add cast[char](cast[uint8](x))

proc main =
  # -- RFC 4648 base64 test vectors --------------------------------------
  assert base64Encode("") == ""
  assert base64Encode("f") == "Zg=="
  assert base64Encode("fo") == "Zm8="
  assert base64Encode("foo") == "Zm9v"
  assert base64Encode("foob") == "Zm9vYg=="
  assert base64Encode("fooba") == "Zm9vYmE="
  assert base64Encode("foobar") == "Zm9vYmFy"

  # same vectors without padding / with the URL-safe alphabet
  assert base64Encode("f", pad = false) == "Zg"
  assert base64Encode("fo", pad = false) == "Zm8"
  assert base64Encode("foobar", pad = false) == "Zm9vYmFy"
  assert base64Encode("f", urlSafe = true) == "Zg=="
  assert base64Encode("foobar", urlSafe = true) == "Zm9vYmFy"

  # -- RFC 4648 base16 (hex) test vectors (lowercase) --------------------
  assert hexEncode("") == ""
  assert hexEncode("f") == "66"
  assert hexEncode("fo") == "666f"
  assert hexEncode("foo") == "666f6f"
  assert hexEncode("foob") == "666f6f62"
  assert hexEncode("fooba") == "666f6f6261"
  assert hexEncode("foobar") == "666f6f626172"

  # -- crate doc examples --------------------------------------------------
  assert base64Encode("Hello, world!") == "SGVsbG8sIHdvcmxkIQ=="
  var outp = ""
  assert base64Decode("SGVsbG8sIHdvcmxkIQ==", outp)
  assert outp == "Hello, world!"
  assert hexEncode("Hello") == "48656c6c6f"
  var hout = ""
  assert hexDecode("48656C6C6F", hout) # uppercase accepted
  assert hout == "Hello"

  # -- crate test_base64 / test_base64_no_std -----------------------------
  let bin = bytes(@[1, 5, 11, 15, 19, 131, 122])
  let b64 = base64Encode(bin)
  assert b64 == "AQULDxODeg=="
  var bin2 = ""
  assert base64Decode(b64, bin2)
  assert bin2 == bin

  # -- crate test_base64_mising_padding -----------------------------------
  var dbuf = ""
  assert not base64Decode("AA", dbuf)
  assert base64Decode("AA", dbuf, pad = false)
  assert dbuf == "\x00"
  assert not base64Decode("AAA", dbuf)
  assert base64Decode("AAA", dbuf, pad = false)
  assert dbuf == bytes(@[0, 0])

  # -- crate test_base64_invalid_padding -----------------------------------
  assert base64Decode("AA==", dbuf)
  assert dbuf == "\x00"
  assert not base64Decode("AA=", dbuf)

  # -- crate test_base64_non_canonical -------------------------------------
  assert not base64Decode("AB==", dbuf)
  assert not base64Decode("AB", dbuf, pad = false)

  # -- crate test_base64_no_padding_rejects_padding ------------------------
  assert not base64Decode("AA==", dbuf, pad = false)
  assert not base64Decode("AAA=", dbuf, pad = false)

  # -- URL-safe doc examples ------------------------------------------------
  let binaryData = bytes(@[251, 239, 190, 222])
  assert base64Encode(binaryData, urlSafe = true) == "----3g=="
  assert base64Encode(binaryData, urlSafe = true, pad = false) == "----3g"
  var uout = ""
  assert base64Decode("----3g==", uout, urlSafe = true)
  assert uout == binaryData
  assert base64Decode("----3g", uout, urlSafe = true, pad = false)
  assert uout == binaryData
  # '+'/'/' are invalid in the URL-safe alphabet and vice versa
  assert not base64Decode("++//", uout, urlSafe = true)
  assert not base64Decode("----", uout)

  # -- crate test_hex / test_hex_no_std -------------------------------------
  let hexBin = bytes(@[1, 5, 11, 15, 19, 131])
  let hexS = hexEncode(hexBin)
  assert hexS == "01050b0f1383"
  var hexBuf = ""
  assert hexDecode(hexS, hexBuf)
  assert hexBuf == hexBin

  # -- hex strictness --------------------------------------------------------
  assert not hexDecode("0", hexBuf) # odd length
  assert not hexDecode("zz", hexBuf) # invalid characters
  assert not hexDecode("0g", hexBuf)
  assert hexDecode("0b", hexBuf) # lowercase is fine
  assert hexBuf == "\x0B"
  assert hexDecode("AB", hexBuf) # uppercase is fine
  assert hexBuf == "\xAB"
  assert hexEncode("\x0B", true) == "0B"
  assert hexEncode("\x0B") == "0b"

  # -- roundtrip sweep over random-ish binary strings -----------------------
  var rng = 987654321
  for len in 0 ..< 33:
    var data = ""
    for k in 0 ..< len:
      rng = (rng * 1103515245 + 12345) mod 2147483648
      data.add cast[char](cast[uint8](rng mod 256))
    for urlSafe in [false, true]:
      for pad in [true, false]:
        let enc = base64Encode(data, urlSafe, pad)
        var dec = ""
        assert base64Decode(enc, dec, urlSafe, pad)
        assert dec == data
        assert verify(dec, data)
    var hdec = ""
    assert hexDecode(hexEncode(data), hdec)
    assert hdec == data
    assert hexDecode(hexEncode(data, true), hdec)
    assert hdec == data

  # -- verify ----------------------------------------------------------------
  assert verify("", "")
  assert verify("abc", "abc")
  assert not verify("abc", "abd")
  assert not verify("abc", "ab")
  assert not verify("", "a")

  echo "ctcodecs: all tests passed"

main()
