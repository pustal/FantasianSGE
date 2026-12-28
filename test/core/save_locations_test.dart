import 'dart:io';

import 'package:fantasian_sge/src/core/save_exception.dart';
import 'package:fantasian_sge/src/core/save_locations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SaveLocations.displayPath', () {
    SaveLocations on(String platform) => SaveLocations(
      platform: platform,
      environment: <String, String>{'HOME': '/Users/eduardo'},
    );

    test('shortens paths inside the home folder to ~ on macOS and Linux', () {
      expect(
        on('macos').displayPath('/Users/eduardo/Documents/FantasianSGE Backups'),
        '~/Documents/FantasianSGE Backups',
      );
      expect(on('linux').displayPath('/Users/eduardo'), '~');
    });

    test('leaves paths outside the home folder alone', () {
      expect(on('macos').displayPath('/Volumes/USB/root.json'), '/Volumes/USB/root.json');
      // A sibling whose name merely starts with the home folder's is outside it.
      expect(on('macos').displayPath('/Users/eduardo2/root.json'), '/Users/eduardo2/root.json');
    });

    test('leaves Windows paths alone', () {
      expect(on('windows').displayPath('/Users/eduardo/root.json'), '/Users/eduardo/root.json');
    });
  });

  group('SaveLocations.macSaveAccess', () {
    const String save =
        '/Users/eduardo/Library/Containers/com.mistwalkercorp.fantasian/Data/Library/Application Support/FANTASIAN';
    const String container = '/Users/eduardo/Library/Containers/com.mistwalkercorp.fantasian';

    /// How macOS answers for a protected folder: EPERM, errno 1.
    const OSError notPermitted = OSError('Operation not permitted', 1);
    const OSError missing = OSError('No such file or directory', 2);

    /// A Mac whose folders answer as [answers] says (no entry: readable).
    SaveLocations mac(Map<String, OSError> answers) => SaveLocations(
      platform: 'macos',
      environment: <String, String>{'HOME': '/Users/eduardo'},
      listDirectory: (String path) {
        final OSError? error = answers[path];
        if (error != null) {
          throw FileSystemException('Directory listing failed', path, error);
        }
      },
    );

    test('a readable save folder is granted', () {
      expect(mac(<String, OSError>{}).macSaveAccess(), MacSaveAccess.granted);
      expect(mac(<String, OSError>{}).macSaveFolder(), save);
    });

    test('a protected folder is denied, not "no save" (the macOS 27 case)', () {
      final SaveLocations locations = mac(<String, OSError>{save: notPermitted});
      expect(locations.macSaveAccess(), MacSaveAccess.denied);
      expect(locations.macSaveFolder(), isNull);
    });

    test('a protected app folder is denied too', () {
      expect(
        mac(<String, OSError>{save: missing, container: notPermitted}).macSaveAccess(),
        MacSaveAccess.denied,
      );
    });

    test('a game that ran but never saved, and a game never run', () {
      expect(mac(<String, OSError>{save: missing}).macSaveAccess(), MacSaveAccess.noSaveYet);
      expect(
        mac(<String, OSError>{save: missing, container: missing}).macSaveAccess(),
        MacSaveAccess.gameNotFound,
      );
    });

    test('not a Mac', () {
      expect(SaveLocations(platform: 'linux').macSaveAccess(), MacSaveAccess.notMac);
    });
  });

  group('SaveException.guardAccess', () {
    test('turns a macOS refusal into the Full Disk Access error', () async {
      await expectLater(
        SaveException.guardAccess<void>(
          '/x',
          () async => throw const FileSystemException('Cannot open file', '/x', OSError('Operation not permitted', 1)),
          onMac: true,
        ),
        throwsA(isA<SaveException>().having((SaveException e) => e.needsMacAccess, 'needsMacAccess', isTrue)),
      );
    });

    test('leaves other errors alone', () async {
      await expectLater(
        SaveException.guardAccess<void>(
          '/x',
          () async => throw const PathNotFoundException('/x', OSError('No such file or directory', 2)),
          onMac: true,
        ),
        throwsA(isA<PathNotFoundException>()),
      );
    });
  });
}
