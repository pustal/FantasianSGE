/// A thin wrapper over the native file dialogs, so screens never talk to the
/// plugin directly and tests can substitute a fake.
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../../core/save_exception.dart';

/// Native open/save dialogs.
///
/// Every method turns a plugin failure into a [SaveException], so the screens
/// can show it in their error banner instead of the failure vanishing into an
/// unhandled async error (which is what made the dialogs look dead).
class FileDialogs {
  /// Creates the real implementation.
  const FileDialogs();

  /// Whether the entitlement check has been switched off in this process.
  ///
  /// A static, because [FileDialogs] is a const value class created by every
  /// screen while the switch is a process-wide setting of the native plugin.
  static bool _entitlementCheckSkipped = false;

  /// Whether the platform can pick a whole folder. Desktop only: on iOS a
  /// folder pick hands back a security-scoped URL the app cannot simply walk,
  /// so players there pick files or a zip instead.
  bool get canPickFolders => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  /// Lets the player pick one or more files and returns their local paths
  /// (empty when cancelled). On iOS the plugin copies picked files into the
  /// app's temporary folder, so the returned paths are always readable.
  Future<List<String>> pickFiles({required String title}) => _guard(() async {
    final List<PlatformFile> files = await FilePicker.pickFiles(dialogTitle: title);
    return <String>[
      for (final PlatformFile file in files)
        if (file.path case final String path) path,
    ];
  });

  /// Lets the player pick a folder and returns its local path; `null` when
  /// cancelled.
  ///
  /// [FilePicker.pickDirectory] answers with a URI. On the desktop platforms
  /// this app picks folders on (see [canPickFolders]) it is always a `file:`
  /// URI; anything else could not be walked with `dart:io`, so it is refused
  /// with an explanation rather than passed on as a path that does not exist.
  Future<String?> pickFolder({required String title, String? initialDirectory}) => _guard(() async {
    final Uri? folder = await FilePicker.pickDirectory(
      dialogTitle: title,
      initialDirectory: initialDirectory,
    );
    if (folder == null) {
      return null;
    }
    if (folder.scheme != 'file') {
      throw SaveException(
        'That folder cannot be opened directly ($folder).',
        hint: 'Pick its files, or a zip of the folder, instead.',
      );
    }
    return folder.toFilePath();
  });

  /// Shows a save dialog for [bytes]. Returns where it was saved, or `null`
  /// when the player cancelled. On iOS this is the Files "Save to" sheet.
  Future<String?> saveBytes({
    required String title,
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) => _guard(() async {
    final Uri? uri = await FilePicker.saveFile(
      dialogTitle: title,
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );
    if (uri == null) {
      return null;
    }
    return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  });

  /// Runs one dialog call after making sure the plugin will show it, and
  /// converts plugin errors into [SaveException]s.
  Future<T> _guard<T>(Future<T> Function() call) async {
    await _skipEntitlementCheckOnMac();
    try {
      return await call();
    } on PlatformException catch (error) {
      throw SaveException(
        'The file dialog could not open (${error.code}).',
        hint: error.message,
      );
    }
  }

  /// Turns off the plugin's macOS entitlement check, once per process.
  ///
  /// Before showing any dialog, file_picker on macOS insists on the App
  /// Sandbox file-access entitlements (`files.user-selected.*`) and refuses
  /// every pick and save without them. FantasianSGE is deliberately not
  /// sandboxed (it must reach FANTASIAN's container), so it has no reason to
  /// declare them, and the plugin provides this switch for exactly that case.
  Future<void> _skipEntitlementCheckOnMac() async {
    if (_entitlementCheckSkipped || !Platform.isMacOS) {
      return;
    }
    await FilePicker.skipEntitlementsChecks();
    _entitlementCheckSkipped = true;
  }
}
