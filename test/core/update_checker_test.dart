import 'dart:convert';
import 'dart:io';

import 'package:fantasian_sge/src/core/constants.dart';
import 'package:fantasian_sge/src/core/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

/// GitHub's answer for a release tagged [tag], with assets named the way the
/// build scripts name them (the 1.0.0 release has exactly these).
String release(String tag) => jsonEncode(<String, Object?>{
  'tag_name': tag,
  'html_url': 'https://github.com/pustal/FantasianSGE/releases/tag/$tag',
  'body': '## What\'s new\n\n- Save editor',
  'assets': <Map<String, String>>[
    for (final String name in <String>[
      'FantasianSGE-$tag-20261227-1900-ios-simulator.zip',
      'FantasianSGE-$tag-20261227-1900-macos-unsigned-skia.zip',
      'FantasianSGE-$tag-20261227-1900-macos-unsigned.zip',
      'FantasianSGE-$tag-20261227-1900-linux-x64.tar.gz',
      'FantasianSGE-$tag-20261227-1900-windows-x64.zip',
    ])
      <String, String>{'name': name, 'browser_download_url': 'https://example.test/$name'},
  ],
});

/// A checker for version [current] on [platform] that answers with
/// [status] and [body] instead of contacting GitHub.
UpdateChecker checker({
  String current = '1.1.0',
  String platform = 'macos',
  int status = 200,
  String body = '',
  Object? error,
}) => UpdateChecker(
  current: AppVersion.tryParse(current),
  platform: platform,
  get: (Uri uri) async {
    expect(uri, AppLinks.latestReleaseApi);
    if (error != null) {
      throw error;
    }
    return (status: status, body: body);
  },
);

void main() {
  group('AppVersion', () {
    test('parses tags with or without v, and short or suffixed versions', () {
      expect(AppVersion.tryParse('1.0.0').toString(), '1.0.0');
      expect(AppVersion.tryParse('v2.3.4').toString(), '2.3.4');
      expect(AppVersion.tryParse('1.2').toString(), '1.2.0');
      expect(AppVersion.tryParse('1.2.0-beta+5').toString(), '1.2.0');
      expect(AppVersion.tryParse('latest'), isNull);
    });

    test('compares numerically, not as text', () {
      expect(AppVersion.tryParse('1.10.0')!.isNewerThan(AppVersion.tryParse('1.9.9')!), isTrue);
      expect(AppVersion.tryParse('1.1.0')!.isNewerThan(AppVersion.tryParse('1.1.0')!), isFalse);
    });

    test('the app\'s own version is a valid one', () {
      expect(AppVersion.tryParse(AppInfo.version), isNotNull);
    });
  });

  group('UpdateChecker', () {
    test('finds a newer release and the right download for each platform', () async {
      final Map<String, String?> expected = <String, String?>{
        'macos': '-macos-unsigned.zip',
        'windows': '-windows-x64.zip',
        'linux': '-linux-x64.tar.gz',
        'ios': null, // no player download for iOS: the release page instead
      };
      for (final MapEntry<String, String?> e in expected.entries) {
        final UpdateCheckResult result =
            await checker(platform: e.key, body: release('1.2.0')).check();
        final UpdateAvailable update = switch (result) {
          final UpdateAvailable u => u,
          _ => fail('${e.key}: expected an update, got $result'),
        };
        expect(update.version.toString(), '1.2.0');
        expect(update.releasePage.path, endsWith('/releases/tag/1.2.0'));
        if (e.value == null) {
          expect(update.download, isNull, reason: e.key);
        } else {
          expect(update.download.toString(), endsWith(e.value!), reason: e.key);
        }
      }
    });

    test('the same or an older release is up to date', () async {
      expect(await checker(body: release('1.1.0')).check(), isA<UpToDate>());
      expect(await checker(body: release('1.0.0')).check(), isA<UpToDate>());
    });

    test('failures become results, never exceptions', () async {
      Future<String> reason(UpdateChecker c) async => switch (await c.check()) {
        UpdateCheckFailed(:final String reason) => reason,
        final UpdateCheckResult other => 'not a failure: $other',
      };
      expect(await reason(checker(status: 404)), contains('No release'));
      expect(await reason(checker(status: 403)), contains('limiting'));
      expect(await reason(checker(status: 500)), contains('500'));
      expect(await reason(checker(body: '<html>')), contains('could not be read'));
      expect(await reason(checker(body: release('nightly'))), contains('no version'));
      expect(await reason(checker(error: const SocketException('offline'))), contains('internet'));
    });
  });
}
