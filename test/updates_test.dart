import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/updates.dart';

void main() {
  test(
    'Stable versions compare numerically and reject prerelease or ambiguous input',
    () {
      expect(compareVersions('1.10.0', '1.9.9'), 1);
      expect(compareVersions('1.1.0', '1.1.0'), 0);
      expect(compareVersions('1.0.9', '1.1.0'), -1);
      for (final bad in ['v1.1.0', '1.2.3-rc', '01.0.0', '2..0']) {
        expect(() => compareVersions(bad, '1.1.0'), throwsFormatException);
      }
    },
  );
  test(
    'Release redirects require HTTPS, a trusted exact host and no credentials',
    () {
      expect(
        trustedAsset(
          Uri.parse('https://release-assets.githubusercontent.com/binary'),
        ),
        true,
      );
      for (final url in [
        'http://github.com',
        'https://user@github.com',
        'https://github.com.attacker.net',
        'https://github.com:1234',
      ]) {
        expect(trustedAsset(Uri.parse(url)), false);
      }
    },
  );
  test(
    'Reject mismatched GitHub assets, hashes, publishers and downgrades',
    () {
      final hash = 'a' * 64;
      final file = {
        'name': androidAsset,
        'size': 42,
        'digest': 'sha256:$hash',
        'browser_download_url':
            'https://github.com/$repo/releases/download/v1.2.0/Notes.apk',
      };
      final r = {
        'tag_name': 'v1.2.0',
        'assets': [file],
      };
      final asset = ReleaseAsset(r, androidAsset);
      final m = {
        'schema': 1,
        'repo': repo,
        'tag': 'v1.2.0',
        'version': '1.2.0',
        'code': 67,
        'size': 42,
        'sha256': hash,
        'publisher': cert,
        'asset': androidAsset,
        'product': 'com.luna.notes',
        'platform': 'android-universal',
        'trust': 'apk-v1',
        'minimumOS': 'API 24',
      };
      verifyMetadata(m, asset, '1.2.0', 66, false);
      for (final k in m.keys) {
        expect(
          () => verifyMetadata(
            {...m, k: k == 'code' ? 66 : 'bad'},
            asset,
            '1.2.0',
            66,
            false,
          ),
          throwsFormatException,
          reason: k,
        );
      }
      file['browser_download_url'] =
          'https://github.com/other/app/releases/download/v1.2.0/Notes.apk';
      expect(() => ReleaseAsset(r, androidAsset), throwsFormatException);
    },
  );
  test('Skip is local and scoped to the offered version', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final u = Updates(Vault(File('${dir.path}/index.json')))
      ..available = '1.2.0';
    u.later(true);
    expect(u.due, false);
    u.available = '1.3.0';
    expect(u.due, true);
  });
}
