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
}
