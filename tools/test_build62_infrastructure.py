#!/usr/bin/env python3
"""Offline regression tests of repository bootstrap and workflow contracts."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('bootstrap', ROOT/'tool/bootstrap_platform.py')
bootstrap=importlib.util.module_from_spec(spec);spec.loader.exec_module(bootstrap)

class InfrastructureTests(unittest.TestCase):
    def test_bootstrap_preserves_source_and_refuses_overwrite(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);(root/'tool/windows').mkdir(parents=True);(root/'lib').mkdir()
            (root/'lib/main.dart').write_text('original')
            # __file__ is included in the generator's input fingerprint.
            (root/'tool/bootstrap_platform.py').write_bytes((ROOT/'tool/bootstrap_platform.py').read_bytes())
            (root/'tool/prepare_windows.py').write_text('prepare')
            calls=[]
            def fake_run(*args, **kwargs):
                calls.append(args)
                if 'create' in args:
                    scratch=Path(args[-1]);(scratch/'windows').mkdir(parents=True)
                    (scratch/'windows/runner.txt').write_text('generated')
                    (scratch/'lib').mkdir();(scratch/'lib/main.dart').write_text('template')
            with patch.object(bootstrap,'ROOT',root),patch.object(bootstrap,'__file__',str(root/'tool/bootstrap_platform.py')),patch.object(bootstrap.shutil,'which',return_value='flutter'),patch.object(bootstrap.subprocess,'check_output',return_value=json.dumps({'frameworkVersion':'3.38.5'})),patch.object(bootstrap,'run',side_effect=fake_run):
                bootstrap.bootstrap('windows');self.assertEqual((root/'lib/main.dart').read_text(),'original')
                self.assertTrue((root/'windows/.notes-generated').exists());self.assertEqual(len(calls),2)
                bootstrap.bootstrap('windows');self.assertEqual(len(calls),2)
                (root/'tool/prepare_windows.py').write_text('changed')
                with self.assertRaises(SystemExit):bootstrap.bootstrap('windows')
                self.assertEqual((root/'windows/runner.txt').read_text(),'generated')
    def test_workflows_build_checked_in_source(self):
        for platform in ('android','windows'):
            text=(ROOT/f'.github/workflows/build-{platform}.yml').read_text()
            self.assertNotIn('Notes-source.zip',text)
            self.assertIn(f'bootstrap_platform.py {platform}',text)
            self.assertIn('flutter test',text)
            self.assertIn('release_evidence.py',text)
        android=(ROOT/'.github/workflows/build-android.yml').read_text()
        self.assertIn('NOTES_SIGNING_BUNDLE',android);self.assertIn('APK certificate mismatch',android)
    def test_no_signing_material_in_source_tree(self):
        tracked=[ROOT/'lib',ROOT/'tool',ROOT/'test',ROOT/'tools',ROOT/'.github']
        for path in (p for folder in tracked for p in folder.rglob('*')):
            if path.is_file():
                self.assertNotIn(path.suffix.lower(),{'.p12','.pfx','.jks','.keystore','.pem','.key','.exe','.dll','.apk'})
                self.assertFalse(path.name.startswith('NOTES_SIGNING_BUNDLE'))

if __name__=='__main__':unittest.main()
