"""Restore private signing data only on the ephemeral build runner."""
import base64
import json
import os
import re
from pathlib import Path

try:
    data = json.loads(base64.b64decode(os.environ['NOTES_SIGNING_BUNDLE'].strip(), validate=True))
    password = data['password']
    if not re.fullmatch(r'[A-Za-z0-9_-]{32,128}', password):
        raise ValueError('Invalid signing password format')
    keystore = base64.b64decode(data['keystore'], validate=True)
except Exception:
    raise SystemExit('Invalid NOTES_SIGNING_BUNDLE. Copy the complete secret file.') from None

# Mask the decoded password as well as the original GitHub secret.
print('::add-mask::' + password)
os.umask(0o077)
Path('android/app/notes-release.p12').write_bytes(keystore)
Path('android/key.properties').write_text(
    'storeFile=notes-release.p12\nstorePassword=' + password +
    '\nkeyPassword=' + password + '\nkeyAlias=luna-notes\n')
print('Permanent signing key restored.')
