#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Extract KSU_EXPECTED_SIZE/HASH from the FinaSU CI APK resolved for this build.
set -euo pipefail

apk=${1:-}
[[ -f $apk ]] ||
    { printf 'usage: resolve-manager-signature.sh /path/to/finasu.apk\n' >&2; exit 2; }

python3 - "$apk" <<'PY'
import hashlib
import struct
import sys


def lp(buf, off):
    size = struct.unpack("<I", buf[off:off + 4])[0]
    return buf[off + 4:off + 4 + size], off + 4 + size


data = open(sys.argv[1], "rb").read()
eocd = data.rfind(b"PK\x05\x06")
if eocd < 0:
    sys.exit("APK: end of central directory not found")
_, _, _, _, _, cd_size, cd_off, _ = struct.unpack("<IHHHHIIH", data[eocd:eocd + 22])
footer = data[cd_off - 24:cd_off]
block_size = struct.unpack("<Q", footer[:8])[0]
if footer[8:] != b"APK Sig Block 42":
    sys.exit("APK: signing block not found")

block = data[cd_off - (block_size + 8):cd_off]
pos = 8
v2 = None
while pos + 12 <= len(block) - 24:
    length = struct.unpack("<Q", block[pos:pos + 8])[0]
    pair_id = struct.unpack("<I", block[pos + 8:pos + 12])[0]
    value = block[pos + 12:pos + 8 + length]
    if pair_id == 0x7109871A:
        v2 = value
        break
    pos += 8 + length
if v2 is None:
    sys.exit("APK: v2 signature block not found")

signers, _ = lp(v2, 0)
signer, _ = lp(signers, 0)
signed_data, _ = lp(signer, 0)
_, off = lp(signed_data, 0)
certs, _ = lp(signed_data, off)
cert, _ = lp(certs, 0)

print("KSU_EXPECTED_SIZE=0x%x" % len(cert))
print("KSU_EXPECTED_HASH=%s" % hashlib.sha256(cert).hexdigest())
PY
