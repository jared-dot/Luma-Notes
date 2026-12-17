"""Run only after final signing and packaging. Does not publish or sign."""
import hashlib
import json
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
platform, source, output = sys.argv[1:]
if platform not in ('android', 'windows'):
    raise SystemExit('Expected android or windows')
android = platform == 'android'
version, code = re.search(r'^version: (\d+\.\d+\.\d+)\+(\d+)$',
                          (root/'pubspec.yaml').read_text(), re.M).groups()
certificate = (root/'SIGNING_CERTIFICATE.txt').read_text().splitlines()[-1].replace(':','').lower()
if not re.fullmatch('[0-9a-f]{64}', certificate):
    raise SystemExit('Invalid signing certificate')
payload = Path(source)
sha = hashlib.sha256()
with payload.open('rb') as stream:
    for block in iter(lambda: stream.read(1024*1024), b''):
        sha.update(block)
metadata = dict(schema=1, repo='jared-dot/Luma-Notes', version=version,
                tag='v'+version, code=int(code), product='com.luna.notes',
                publisher=certificate if android else 'Luma Notes',
                platform='android-universal' if android else 'windows-x64',
                minimumOS='API 24' if android else 'Windows 10',
                trust='apk-v1' if android else 'rsa-sha256-v1',
                asset='Notes.apk' if android else 'Notes-Windows-x64-portable.zip',
                size=payload.stat().st_size, sha256=sha.hexdigest())
Path(output).write_bytes(json.dumps(metadata, sort_keys=True).encode('utf8'))
