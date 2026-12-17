import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/model.dart';
import 'package:notes/updates.dart';

class _Headers implements HttpHeaders {
  final Map<String, String> values;
  _Headers(this.values);
  @override
  String? value(String key) => values[key];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  @override
  final HttpHeaders headers;
  @override
  final int contentLength = -1;
  _Response(
    this.statusCode,
    List<int> bytes, [
    Map<String, String> values = const {},
  ]) : headers = _Headers(values),
       super(Stream.value(bytes));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Updates extends Updates {
  _Updates(super.v);
  int calls = 0;
  late HttpClientResponse response;
  @override
  bool get supported => true;
  @override
  Future<void> installedInfo() async {}
  @override
  Future<HttpClientResponse> request(Uri u, {bool api = false}) async {
    calls++;
    return response;
  }
}

void main() {
  late Directory temp;
  late _Updates service;
  setUp(() {
    temp = Directory.systemTemp.createTempSync();
    service = _Updates(Vault(File('${temp.path}/index.json')));
  });
  tearDown(() => temp.deleteSync(recursive: true));
  test(
    'Disabled polling, manual check, 304 and rate limit respect deadlines',
    () async {
      service.save('auto', false);
      await service.check();
      expect(service.calls, 0);
      service.response = _Response(
        200,
        utf8.encode(
          jsonEncode({
            'draft': false,
            'prerelease': false,
            'published_at': '2026-01-01',
            'tag_name': 'v1.0.9',
          }),
        ),
        {'etag': 'test'},
      );
      await service.check(manual: true);
      expect(service.status, 'Up to date');
      service.response = _Response(304, []);
      await service.check(manual: true);
      expect(service.status, 'Up to date');
      service.response = _Response(429, [], {'retry-after': '7200'});
      await service.check(manual: true);
      await service.check(manual: true);
      expect(service.calls, 3);
      expect(service.status, contains('Rate limited'));
    },
  );
  test(
    'Draft, prerelease and malformed API responses never offer installation',
    () async {
      for (final change in [
        {'draft': true},
        {'prerelease': true},
        {'tag_name': 'bad'},
      ]) {
        service.response = _Response(
          200,
          utf8.encode(
            jsonEncode({
              'draft': false,
              'prerelease': false,
              'tag_name': 'v2.0.0',
              'published_at': '2026-01-01',
              ...change,
            }),
          ),
        );
        await service.check(manual: true);
        expect(service.due, false);
        expect(service.asset, isNull);
        expect(service.last, 0);
      }
    },
  );
  test(
    'Streaming detects truncation, excess, tampering and cancellation',
    () async {
      final bytes = [1, 2, 3, 4];
      final asset = ReleaseAsset({
        'tag_name': 'v1.2.0',
        'assets': [
          {
            'name': androidAsset,
            'size': 4,
            'digest': 'sha256:${sha256.convert(bytes)}',
            'browser_download_url':
                'https://github.com/$repo/releases/download/v1.2.0/Notes.apk',
          },
        ],
      }, androidAsset);
      final file = File('${temp.path}/candidate');
      service.response = _Response(200, bytes);
      await service.download(asset, file, payload: true);
      expect(file.readAsBytesSync(), bytes);
      for (final data in [
        [1],
        [1, 2, 3, 4, 5],
        [1, 2, 3, 0],
        bytes,
      ]) {
        service.canceled = identical(data, bytes);
        service.response = _Response(200, data);
        await expectLater(
          service.download(asset, file, payload: true),
          throwsFormatException,
        );
      }
    },
  );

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
