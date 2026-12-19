"""Join verified public APK signature blocks and ZIP metadata with unmodified Android build payloads. Never handles keys."""
import base64, hashlib, json, zlib
from pathlib import Path
import sys

def sha256(data):
    return hashlib.sha256(data).hexdigest()

source, output = map(Path, sys.argv[1:])
output.mkdir(exist_ok=True)
checks = []
for role in ['customer','merchant','rider','admin']:
    manifest = json.loads(Path(__file__).with_name(role+'.json').read_text())
    raw = (source/f'pacha-eats-{role}-unsigned.apk').read_bytes()
    if sha256(raw) != manifest['payload']:
        raise ValueError(f'Build hash mismatch for {role}')
    meta = zlib.decompress(base64.b64decode(manifest['metadata']))
    offset = 0
    apk = bytearray()
    for size, start, length in manifest['segments']:
        apk.extend(meta[offset:offset+size])
        offset += size
        apk.extend(raw[start:start+length])
    apk.extend(meta[offset:])
    if sha256(apk) != manifest['apk']:
        raise ValueError(f'Signed APK hash mismatch for {role}')
    name=f'pacha-eats-{role}-qa.apk'
    (output/name).write_bytes(apk)
    checks.append(f'{sha256(apk)}  {name}')
(output/'SHA256SUMS.txt').write_text(chr(10).join(checks)+chr(10))
