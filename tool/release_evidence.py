#!/usr/bin/env python3
"""Collect build provenance and query public OSV advisories for hosted Pub deps.
No source, signing material, machine identifiers or private data is uploaded.
An unavailable scan is explicitly recorded, never treated as a clean scan.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import urllib.request
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    out = args.output
    out.mkdir(parents=True, exist_ok=True)
    flutter = shutil.which('flutter') or shutil.which('flutter.bat')
    if not flutter:
        raise SystemExit('Flutter not on PATH')
    def cmd(*args):
        return subprocess.check_output(args, text=True, encoding='utf-8')
    sdk = json.loads(cmd(flutter, '--version', '--machine'))
    deps = json.loads(cmd(flutter, 'pub', 'deps', '--json'))
    (out / 'flutter-version.json').write_text(json.dumps(sdk, indent=2), encoding='utf-8')
    (out / 'pub-dependencies.json').write_text(json.dumps(deps, indent=2), encoding='utf-8')
    lock = Path('pubspec.lock')
    if not lock.is_file():
        raise SystemExit('Dependency lockfile missing after pub get')
    shutil.copyfile(lock, out / 'pubspec.lock')
    provenance = {'commit': os.environ.get('GITHUB_SHA') or cmd('git', 'rev-parse', 'HEAD').strip(), 'run_id': os.environ.get('GITHUB_RUN_ID'), 'runner_os': os.environ.get('RUNNER_OS'), 'lock_sha256': hashlib.sha256(lock.read_bytes()).hexdigest(), 'flutter': sdk.get('frameworkVersion'), 'engine': sdk.get('engineRevision')}
    (out / 'build-provenance.json').write_text(json.dumps(provenance, indent=2), encoding='utf-8')
    packages = [(p['name'], p['version']) for p in deps.get('packages', []) if p.get('source') == 'hosted' and p.get('name') and p.get('version')]
    report = {'status': 'unavailable', 'scope': 'hosted Dart Pub packages only; excludes Flutter engine, Gradle, native libraries and OS runtime', 'package_count': len(packages)}
    try:
        if not packages:
            raise ValueError('No hosted package inventory')
        queries = [{'package': {'name': n, 'ecosystem': 'Pub'}, 'version': v} for n, v in packages]
        request = urllib.request.Request('https://api.osv.dev/v1/querybatch', data=json.dumps({'queries': queries}).encode(), headers={'Content-Type': 'application/json'}, method='POST')
        with urllib.request.urlopen(request, timeout=45) as response:
            results = json.load(response)['results']
        if len(results) != len(packages) or any('next_page_token' in x for x in results):
            raise ValueError('Incomplete advisory response')
        findings = [{'name': n, 'version': v, 'advisories': [a['id'] for a in result.get('vulns', [])]} for (n,v),result in zip(packages,results) if result.get('vulns')]
        report.update(status='advisories_found' if findings else 'no_known_advisories_returned', findings=findings)
    except Exception as error:
        report['error'] = str(error)
    (out / 'pub-osv.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
    print('OSV:', report['status'], 'for', len(packages), 'hosted packages')
    if report['status'] == 'advisories_found':
        print('::warning::Known Pub advisories returned; review release-evidence/pub-osv.json before distribution.')
    elif report['status'] == 'unavailable':
        print('::warning::OSV scan unavailable; no security clearance inferred.')


if __name__ == '__main__':
    main()
