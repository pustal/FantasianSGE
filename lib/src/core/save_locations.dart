/// Finds the game's save locations on the machine the app is running on.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'constants.dart';
import 'save_exception.dart';

/// Whether this app can reach FANTASIAN's save folder on this Mac.
enum MacSaveAccess {
  /// Not running on macOS.
  notMac,

  /// FANTASIAN has never run on this Mac (it has no app folder).
  gameNotFound,

  /// FANTASIAN's folder is there and readable, but it has not saved yet.
  noSaveYet,

  /// macOS refuses access to FANTASIAN's app folder. Since macOS 14 an app
  /// needs permission to read another app's data; on macOS 27 there is no
  /// prompt any more, so the refusal is silent until the player grants Full
  /// Disk Access in System Settings.
  denied,

  /// The save folder is there and readable.
  granted,
}

/// Looks up where each release keeps its saves on this computer.
///
/// Everything here is best-effort: a location that cannot be found returns
/// `null` or an empty list, and the UI falls back to a file picker.
final class SaveLocations {
  /// Creates a locator. [environment], [platform] and [listDirectory] can be
  /// overridden in tests; they default to the real process environment, OS
  /// and file system.
  SaveLocations({
    Map<String, String>? environment,
    String? platform,
    void Function(String path)? listDirectory,
  }) : _env = environment ?? Platform.environment,
       _platform = platform ?? Platform.operatingSystem,
       _listDirectory = listDirectory ?? _listForReal;

  final Map<String, String> _env;
  final String _platform;

  /// Lists a folder, throwing [FileSystemException] when it cannot. Used only
  /// to probe access; the listing itself is discarded.
  final void Function(String path) _listDirectory;

  static void _listForReal(String path) => Directory(path).listSync();

  /// Whether the app runs on macOS, the only place the Apple Arcade save can
  /// be read and written directly.
  bool get isMac => _platform == 'macos';

  /// Whether this OS can run the Steam release (Windows, or Linux / Steam
  /// Deck through Proton), so its save folder may exist here.
  bool get canHostSteamSave => _platform == 'windows' || _platform == 'linux';

  /// The Apple Arcade save folder on this Mac, when it exists and this app
  /// may read it. See [macSaveAccess] for why it might be `null`.
  String? macSaveFolder() {
    final String? home = _env['HOME'];
    if (home == null || macSaveAccess() != MacSaveAccess.granted) {
      return null;
    }
    return p.joinAll(<String>[home, ...ArcadeConstants.macSaveFolderSegments]);
  }

  /// Works out whether the save folder can be reached, telling a refusal by
  /// macOS apart from a game that has not saved yet.
  ///
  /// This matters because macOS's refusal is silent: `existsSync` simply
  /// answers `false` for a folder the app may not see, which used to make the
  /// app say FANTASIAN had never saved. Listing the folder instead surfaces the
  /// actual error ("Operation not permitted").
  MacSaveAccess macSaveAccess() {
    final String? home = _env['HOME'];
    if (!isMac || home == null) {
      return MacSaveAccess.notMac;
    }
    // ~/Library/Containers/com.mistwalkercorp.fantasian: FANTASIAN's own app
    // folder. Its name is visible even when its contents are protected.
    final String container = p.joinAll(<String>[
      home,
      ...ArcadeConstants.macSaveFolderSegments.take(3),
    ]);
    final String folder = p.joinAll(<String>[home, ...ArcadeConstants.macSaveFolderSegments]);
    try {
      _listDirectory(folder);
      return MacSaveAccess.granted;
    } on FileSystemException catch (error) {
      if (SaveException.isAccessDenied(error)) {
        return MacSaveAccess.denied;
      }
      // Not there. If the app folder itself is missing the game never ran;
      // otherwise it ran but has not saved. Asking about the app folder may
      // be refused too, which again means "denied", not "missing".
      try {
        _listDirectory(container);
        return MacSaveAccess.noSaveYet;
      } on FileSystemException catch (inner) {
        return SaveException.isAccessDenied(inner)
            ? MacSaveAccess.denied
            : MacSaveAccess.gameNotFound;
      }
    }
  }


  /// Where this app keeps backups of the Mac save folder:
  /// `~/Documents/FantasianSGE Backups`. Kept outside the game's container
  /// so the player can find them in Finder.
  String backupRoot() {
    final String home = _env['HOME'] ?? _env['USERPROFILE'] ?? Directory.systemTemp.path;
    return p.join(home, 'Documents', 'FantasianSGE Backups');
  }

  /// [path] as shown to the player: on macOS and Linux a path inside the home
  /// folder is written `~/...`, which is shorter and keeps the account name
  /// out of screenshots players share when asking for help. Windows paths are
  /// left as they are, since `~` means nothing there.
  String displayPath(String path) {
    final String? home = _env['HOME'];
    if (_platform == 'windows' || home == null || home.isEmpty) {
      return path;
    }
    if (path == home) {
      return '~';
    }
    return p.isWithin(home, path) ? p.join('~', p.relative(path, from: home)) : path;
  }

  /// The path the Mac save folder would have, whether or not it exists. Shown
  /// in help text.
  String macSaveFolderHint() =>
      p.joinAll(<String>['~', ...ArcadeConstants.macSaveFolderSegments]);

  /// Every Neo Dimension `root.json` on this machine, most recently modified
  /// first. Several are possible when more than one Steam account played.
  Future<List<String>> steamRootFiles() async {
    final List<File> found = <File>[];
    for (final String documents in await _documentsCandidates()) {
      final Directory steamFolder = Directory(
        p.join(documents, 'My Games', SteamConstants.gameFolderName, 'Steam'),
      );
      if (!steamFolder.existsSync()) {
        continue;
      }
      for (final FileSystemEntity account in steamFolder.listSync()) {
        final File root = File(p.join(account.path, '_data', SteamConstants.rootFileName));
        if (account is Directory && root.existsSync()) {
          found.add(root);
        }
      }
    }
    found.sort(
      (File a, File b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    return <String>[for (final File file in found) file.path];
  }

  /// Folders that may play the role of "Documents" for the game: the real
  /// Windows Documents folder (which OneDrive often redirects), the usual
  /// fallbacks, and the Proton prefix used on Linux / Steam Deck.
  Future<List<String>> _documentsCandidates() async {
    final List<String> out = <String>[];
    if (_platform == 'windows') {
      final String? registered = await _windowsDocumentsFromRegistry();
      if (registered != null) {
        out.add(registered);
      }
      for (final String? base in <String?>[
        _env['USERPROFILE'],
        _env['OneDrive'],
        _env['OneDriveConsumer'],
      ]) {
        if (base != null) {
          out.add(p.join(base, 'Documents'));
        }
      }
      if (_env['USERPROFILE'] case final String profile) {
        out.add(p.join(profile, 'OneDrive', 'Documents'));
      }
    }
    if (_platform == 'linux') {
      final String? home = _env['HOME'];
      if (home != null) {
        for (final String steam in <String>[
          p.join(home, '.local', 'share', 'Steam'),
          p.join(home, '.steam', 'steam'),
          p.join(home, '.var', 'app', 'com.valvesoftware.Steam', '.local', 'share', 'Steam'),
        ]) {
          out.add(
            p.join(steam, 'steamapps', 'compatdata', SteamConstants.appId, 'pfx', 'drive_c',
                'users', 'steamuser', 'Documents'),
          );
        }
      }
    }
    return out.toSet().toList();
  }

  /// Asks Windows where the Documents folder really is, which accounts for
  /// OneDrive redirection. Uses `reg.exe` so no native plugin is needed.
  Future<String?> _windowsDocumentsFromRegistry() async {
    try {
      final ProcessResult result = await Process.run('reg', <String>[
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders',
        '/v',
        'Personal',
      ]);
      final Object? stdout = result.stdout;
      if (result.exitCode != 0 || stdout is! String) {
        return null;
      }
      // Output line: "    Personal    REG_SZ    C:\Users\me\Documents"
      final RegExpMatch? match = RegExp(r'Personal\s+REG_\w+\s+(.+)').firstMatch(stdout);
      final String? value = match?.group(1)?.trim();
      return value == null || value.isEmpty ? null : _expandWindowsVariables(value);
    } on ProcessException {
      return null;
    }
  }

  /// Expands `%VARIABLE%` references using the process environment.
  String _expandWindowsVariables(String value) => value.replaceAllMapped(
    RegExp('%([^%]+)%'),
    (Match match) => _env[match.group(1)] ?? match.group(0)!,
  );
}
