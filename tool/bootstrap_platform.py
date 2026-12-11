#!/usr/bin/env python3
"""Generate only a missing platform scaffold from pinned Flutter, not app source."""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SDK = '3.38.5'


def run(*args, cwd=ROOT):
    subprocess.run(args, cwd=cwd, check=True)


def bootstrap(platform):
    flutter = shutil.which('flutter') or shutil.which('flutter.bat')
    if not flutter:
        raise SystemExit('Install Flutter 3.38.5 and put flutter on PATH.')
    version = json.loads(subprocess.check_output([flutter, '--version', '--machine'], text=True, cwd=ROOT))
    if version.get('frameworkVersion') != SDK:
        raise SystemExit(f'Expected Flutter {SDK}; got {version.get("frameworkVersion")}')
    native = ROOT / 'tool' / ('native' if platform == 'android' else 'windows')
    prep = ROOT / 'tool' / f'prepare_{platform}.py'
    files = [Path(__file__), prep, *sorted(p for p in native.rglob('*') if p.is_file())]
    digest = hashlib.sha256()
    for path in files:
        digest.update(path.relative_to(ROOT).as_posix().encode()); digest.update(path.read_bytes())
    stamp = f'{SDK}:{digest.hexdigest()}\n'
    target = ROOT / platform
    marker = target / '.notes-generated'
    if target.exists():
        if marker.is_file() and marker.read_text() == stamp:
            print(f'{platform} scaffold already prepared.'); return
        raise SystemExit(f'{target} already exists or preparation changed. Back up signing files and move the generated directory aside before regenerating. No files were removed.')
    with tempfile.TemporaryDirectory(prefix='notes-platform-') as temp:
        scratch = Path(temp) / 'notes'
        run(flutter, 'create', f'--platforms={platform}', '--org', 'com.luna', '--project-name', 'notes', '--no-pub', str(scratch))
        shutil.copytree(scratch / platform, target)
    run(sys.executable, str(prep))
    marker.write_text(stamp)
    print(f'{platform} scaffold prepared; tracked Flutter source was not overwritten.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('platform', choices=['android', 'windows'])
    bootstrap(parser.parse_args().platform)
