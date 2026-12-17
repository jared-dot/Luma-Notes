import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'model.dart';
import 'luna_glass.dart';

const repo = 'jared-dot/Luma-Notes';
const cert = '283fb9041f4513480f41ad45912ced20f42f3be0a55824ec113d252964ac6fc8';
const channel = MethodChannel('luna/update');
const windowsAsset = 'Notes-Windows-x64-portable.zip';
const androidAsset = 'Notes.apk';

int compareVersions(String a, String b) {
  List<int> parse(String s) {
    if (!RegExp(
      r'^(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})\.(0|[1-9]\d{0,7})$',
    ).hasMatch(s))
      throw const FormatException();
    return s.split('.').map(int.parse).toList();
  }

  final x = parse(a), y = parse(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

bool trustedAsset(Uri u) =>
    u.scheme == 'https' &&
    u.port == 443 &&
    u.userInfo.isEmpty &&
    const {
      'github.com',
      'release-assets.githubusercontent.com',
      'objects.githubusercontent.com',
    }.contains(u.host);

class ReleaseAsset {
  ReleaseAsset(Map release, this.name) {
    final asset = (release['assets'] as List).singleWhere(
      (a) => a['name'] == name,
    );
    size = asset['size'] as int;
    digest = asset['digest'] as String;
    url = Uri.parse(asset['browser_download_url']);
    if (size <= 0 ||
        size > 536870912 ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest) ||
        url.toString() !=
            'https://github.com/$repo/releases/download/${release["tag_name"]}/$name')
      throw const FormatException();
  }
  final String name;
  late final int size;
  late final String digest;
  late final Uri url;
}

void verifyMetadata(
  Map m,
  ReleaseAsset asset,
  String version,
  int build,
  bool windows,
) {
  if (m['schema'] != 1 ||
      m['repo'] != repo ||
      m['tag'] != 'v$version' ||
      m['version'] != version ||
      m['code'] is! int ||
      m['code'] <= build ||
      m['asset'] != asset.name ||
      m['size'] != asset.size ||
      m['sha256'] != asset.digest.substring(7) ||
      m['platform'] != (windows ? 'windows-x64' : 'android-universal') ||
      m['minimumOS'] != (windows ? 'Windows 10' : 'API 24') ||
      m['product'] != 'com.luna.notes' ||
      m['publisher'] != (windows ? 'Luma Notes' : cert) ||
      m['trust'] != (windows ? 'rsa-sha256-v1' : 'apk-v1'))
    throw const FormatException();
}

class Updates extends ChangeNotifier {
  static final instances = Expando<Updates>();
  static Updates of(Vault v) => instances[v] ??= Updates(v);
  Updates(this.v);
  final Vault v;
  bool Function()? safe;
  bool installing = false;
  int activeOperations = 0;
  Future<void> protect(Future<void> Function() action) async {
    if (installing) return;
    activeOperations++;
    try {
      await action();
    } finally {
      activeOperations--;
    }
  }

  VoidCallback? offer;
  bool busy = false, downloading = false, canceled = false;
  HttpClient? client;
  Map? release, manifest;
  ReleaseAsset? asset;
  String status = 'Ready', installed = '1.1.0', available = '';
  int build = 66;
  double? progress;
  String get helper =>
      File(Platform.resolvedExecutable).parent.path + '/NotesSetup.exe';
  bool get supported => Platform.isAndroid || Platform.isWindows;
  bool get auto => v.preferences['updates.auto'] != false;
  int get time => DateTime.now().millisecondsSinceEpoch;
  int get last => v.preferences['updates.success'] ?? 0;
  void save(String k, dynamic x) => v.setPreference('updates.$k', x);
  void report(String text) {
    status = text;
    notifyListeners();
  }

  void later(bool skip) {
    save('defer', available);
    save('until', time + (skip ? 315360000000 : 86400000));
  }

  bool get due =>
      available.isNotEmpty &&
      (v.preferences['updates.defer'] != available ||
          time >= (v.preferences['updates.until'] ?? 0));
  void cancel() {
    canceled = true;
    client?.close(force: true);
  }

  Future<HttpClientResponse> request(Uri u, {bool api = false}) async {
    for (var i = 0; i < 5; i++) {
      final req = await client!.getUrl(u).timeout(const Duration(seconds: 15));
      req.followRedirects = false;
      req.headers.set('User-Agent', 'Luma-Notes/$installed');
      if (api && release != null && v.preferences['updates.etag'] is String)
        req.headers.set('If-None-Match', v.preferences['updates.etag']);
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (!res.isRedirect) return res;
      if (api) throw const FormatException();
      u = u.resolve(res.headers.value('location')!);
      if (!trustedAsset(u)) throw const FormatException();
      await res.drain<void>().timeout(const Duration(seconds: 10));
    }
    throw const FormatException();
  }

  Future<void> download(
    ReleaseAsset a,
    File file, {
    bool payload = false,
  }) async {
    if (!payload && a.size > 32768) throw const FormatException();
    final res = await request(a.url);
    if (res.statusCode != 200 ||
        res.contentLength >= 0 && res.contentLength != a.size)
      throw const FormatException();
    final watch = Stopwatch()..start();
    var received = 0, lastTick = 0;
    final out = await file.open(mode: FileMode.write);
    try {
      await for (final bytes in res.timeout(const Duration(seconds: 30))) {
        received += bytes.length;
        if (canceled || received > a.size) throw const FormatException();
        await out.writeFrom(bytes);
        final ms = watch.elapsedMilliseconds;
        if (payload && ms - lastTick >= 200) {
          lastTick = ms;
          progress = received / a.size;
          report(
            '${(100 * progress!).floor()}% · $received / ${a.size} bytes · ${(received / ms).round()} kB/s',
          );
        }
      }
      await out.flush();
    } finally {
      await out.close();
    }
    if (received != a.size ||
        'sha256:${await sha256.bind(file.openRead()).first}' != a.digest)
      throw const FormatException();
  }

  Future<Directory> directory() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/updates',
  ).create(recursive: true);

  Future<void> installedInfo() async {
    final info = await PackageInfo.fromPlatform();
    installed = info.version;
    build = int.parse(info.buildNumber);
    final pending = v.preferences['updates.pending'];
    if (pending is int) {
      if (build >= pending) {
        save('pending', null);
        report('Installed $installed');
      } else if (Platform.isAndroid) {
        final outcome = await channel.invokeMethod<int>('status');
        if (outcome != null && outcome > 0) {
          save('pending', null);
          report('Android installation canceled or failed. Retry when ready.');
        }
      } else {
        report(
          'The previous update did not activate. Check permissions and retry.',
        );
      }
    }
  }

  Future<void> recover() async {
    if (busy) return;
    busy = true;
    try {
      await installedInfo();
      final dir = await directory();
      for (final name in [androidAsset, windowsAsset]) {
        final file = File('${dir.path}/$name');
        if (await file.exists()) await file.delete();
      }
    } catch (_) {
      report('Could not verify installed version. Retry from Settings.');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> check({bool manual = false}) async {
    if (busy ||
        (!manual && (!auto || time < (v.preferences['updates.next'] ?? 0))))
      return;
    if (!supported) return;
    if (time < (v.preferences['updates.retryAfter'] ?? 0)) {
      if (manual)
        report(
          'Rate limited. Retry after ${DateTime.fromMillisecondsSinceEpoch(v.preferences["updates.retryAfter"])}.',
        );
      return;
    }
    busy = true;
    canceled = false;
    report('Checking…');
    var retry = 0;
    try {
      save('attempt', time);
      await installedInfo();
      client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      available = '';
      asset = null;
      manifest = null;
      final res = await request(
        Uri.https('api.github.com', '/repos/$repo/releases/latest'),
        api: true,
      );
      if (res.statusCode == 200) {
        final data = await res
            .timeout(const Duration(seconds: 15))
            .fold<List<int>>([], (a, b) {
              if (a.length + b.length > 1048576) throw const FormatException();
              return a..addAll(b);
            });
        final r = jsonDecode(utf8.decode(data)) as Map;
        if (r['draft'] != false ||
            r['prerelease'] != false ||
            r['published_at'] == null ||
            !(r['tag_name'] as String).startsWith('v'))
          throw const FormatException();
        release = r;
        save('etag', res.headers.value('etag'));
      } else if (res.statusCode != 304 || release == null) {
        final delay = res.headers.value('retry-after');
        retry = int.tryParse(delay ?? '') ?? 0;
        if (delay != null && retry == 0) {
          try {
            retry = max(
              0,
              HttpDate.parse(delay).difference(DateTime.now()).inSeconds,
            );
          } on FormatException {
            /* Fall back to exponential retry. */
          }
        }
        if (res.statusCode == 403 || res.statusCode == 429) {
          final reset = int.tryParse(
            res.headers.value('x-ratelimit-reset') ?? '',
          );
          retry = max(retry, reset == null ? 3600 : reset - time ~/ 1000);
        }
        if (retry > 0) save('retryAfter', time + retry * 1000);
        throw const HttpException('Unavailable');
      }
      final r = release!;
      final version = (r['tag_name'] as String).substring(1);
      if (compareVersions(version, installed) > 0) {
        final win = Platform.isWindows;
        final a = ReleaseAsset(r, win ? windowsAsset : androidAsset);
        if (win &&
            !(r['assets'] as List).any(
              (item) => item['name'] == 'Notes-windows.sig',
            )) {
          throw const FormatException('Missing Windows manifest signature');
        }
        final dir = await directory();
        final metadata = File('${dir.path}/release.json');
        await download(
          ReleaseAsset(r, win ? 'Notes-windows.json' : 'Notes-android.json'),
          metadata,
        );
        final m = jsonDecode(await metadata.readAsString()) as Map;
        verifyMetadata(m, a, version, build, win);
        if (win) {
          await download(
            ReleaseAsset(r, 'Notes-windows.sig'),
            File('${dir.path}/release.sig'),
          );
          if ((await Process.run(helper, ['verify', dir.path])).exitCode != 0)
            throw const FormatException();
        }
        available = version;
        asset = a;
        manifest = m;
      }
      save('failures', 0);
      save('success', time);
      save('next', time + 21600000);
      report(available.isEmpty ? 'Up to date' : 'Update available');
    } catch (e) {
      final n = min<int>(
        8,
        (v.preferences['updates.failures'] as int? ?? 0) + 1,
      );
      save('failures', n);
      save('next', time + 1000 * max(retry, min(21600, 60 * (1 << n))));
      report(
        e is FormatException
            ? 'Release metadata or publisher trust unavailable. Installation blocked.'
            : 'Check failed. Check connection and retry.',
      );
    } finally {
      client?.close(force: true);
      busy = false;
      notifyListeners();
    }
    if (!manual && auto && due) offer?.call();
  }

  Future<void> install() async {
    if (busy || asset == null) return;
    if (activeOperations > 0 || safe?.call() != true) {
      report('Close the editor and finish active operations first.');
      return;
    }
    busy = true;
    canceled = false;
    progress = null;
    installing = true;
    report('Preparing download…');
    File? payload;
    Process? helperProcess;
    bool pendingWritten = false;
    try {
      final a = asset!, dir = await directory(), win = Platform.isWindows;
      payload = File('${dir.path}/${a.name}');
      if (!win && await channel.invokeMethod<bool>('prepare', a.size) != true) {
        report('Allow installs from Notes, then retry.');
        return;
      }
      if (win &&
          (await Process.run(helper, [
                'space',
                dir.path,
                '${a.size}',
              ])).exitCode !=
              0) {
        report('Check available disk space.');
        return;
      }
      client = HttpClient();
      downloading = true;
      report('Downloading…');
      await download(a, payload, payload: true);
      downloading = false;
      if (canceled) return;
      report('Verifying installation…');
      if (safe?.call() != true) {
        report('Finish active work and retry.');
        return;
      }
      save('pending', manifest!['code']);
      pendingWritten = true;
      v.flushViewWhenIdle();
      if (win) {
        final process = await Process.start(helper, [
          'update',
          dir.path,
          '$pid',
        ]);
        helperProcess = process;
        final ready = await process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(minutes: 2));
        if (ready != 'READY' || safe?.call() != true) {
          throw const FormatException();
        }
        v.flushViewWhenIdle();
        process.stdin.writeln('COMMIT');
        await process.stdin.flush();
        exit(0);
      } else {
        await channel.invokeMethod('install', {
          'path': payload.path,
          'code': manifest!['code'],
          'version': available,
          'hash': manifest!['sha256'],
        });
        report('Confirm installation in Android.');
      }
    } catch (e) {
      if (pendingWritten) save('pending', null);
      report(
        canceled
            ? 'Download canceled'
            : 'Installation blocked. Check space, permissions and publisher trust, then retry.',
      );
    } finally {
      client?.close(force: true);
      busy = false;
      installing = false;
      helperProcess?.kill();
      downloading = false;
      progress = null;
      try {
        if (payload != null && await payload.exists()) await payload.delete();
      } on FileSystemException {
        /* Retry cleanup at next launch. */
      }
      notifyListeners();
    }
  }
}

class UpdatePanel extends StatelessWidget {
  const UpdatePanel(this.updates, {super.key, this.popup = false});
  final Updates updates;
  final bool popup;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final u = updates;
      final notes = (u.release?['body'] ?? '').toString();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Installed ${u.installed} (+${u.build})'),
          if (!popup) ...[
            SwitchListTile(
              title: const Text('Automatic checks'),
              value: u.auto,
              onChanged: (x) {
                u.save('auto', x);
                u.report(u.status);
              },
            ),
            if (u.last > 0)
              Text(
                'Last checked ${DateTime.fromMillisecondsSinceEpoch(u.last)}',
              ),
            TextButton(
              onPressed: u.busy ? null : () => u.check(manual: true),
              child: const Text('Check for Updates'),
            ),
          ],
          AnimatedSwitcher(
            duration:
                GlassSettings.of(context).reduceMotion ||
                    MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            child: Text(
              u.status,
              key: ValueKey(u.downloading ? 'progress' : u.status),
            ),
          ),
          if (u.downloading) ...[
            LinearProgressIndicator(value: u.progress),
            TextButton(onPressed: u.cancel, child: const Text('Cancel')),
          ],
          if (u.asset != null) ...[
            Text(
              'v${u.available} · ${(u.asset!.size / 1048576).toStringAsFixed(1)} MB',
            ),
            Text(notes.substring(0, min(1200, notes.length))),
            FilledButton(
              onPressed: u.busy
                  ? null
                  : () {
                      if (!popup) unawaited(presentUpdate(context, u));
                      unawaited(u.install());
                    },
              child: Text(
                Platform.isWindows
                    ? 'Update Now · Install per user'
                    : 'Update Now',
              ),
            ),
            for (final skip in [false, true])
              TextButton(
                onPressed: u.busy
                    ? null
                    : () {
                        u.later(skip);
                        if (popup) Navigator.pop(context);
                      },
                child: Text(skip ? 'Skip This Version' : 'Remind Me Later'),
              ),
          ],
        ],
      );
    },
  );
}

Future<void> presentUpdate(BuildContext context, Updates u) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (c) => ListenableBuilder(
    listenable: u,
    builder: (_, __) => PopScope(
      canPop: !u.busy,
      child: LunaAlertDialog(
        title: Row(
          children: [
            Image.asset('assets/logo.png', width: 36),
            const SizedBox(width: 8),
            const Expanded(child: Text('Notes update')),
          ],
        ),
        content: SingleChildScrollView(child: UpdatePanel(u, popup: true)),
        actions: [
          if (!u.busy)
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close'),
            ),
        ],
      ),
    ),
  ),
);
