/// The single error type the save layer throws for problems a player can act
/// on (missing files, a database with no save in it, a wrong file picked...).
library;

import 'dart:io';

/// A problem the player can act on.
///
/// The UI shows [message] as-is and [hint], when present, underneath it.
/// Anything else that escapes the core layer is a bug and is reported as such.
final class SaveException implements Exception {
  /// Creates an error with a player-facing [message] and an optional [hint].
  const SaveException(this.message, {this.hint, this.needsMacAccess = false});

  /// The error for macOS refusing access to [path], which happens when the app
  /// has not been allowed to read other apps' data (see [needsMacAccess]).
  factory SaveException.macAccessDenied(String path) => SaveException(
    'macOS did not let FantasianSGE open FANTASIAN\'s save.',
    hint: 'FANTASIAN keeps its save inside its own app folder, which macOS protects. '
        'Give FantasianSGE Full Disk Access, then quit and reopen it.\n($path)',
    needsMacAccess: true,
  );

  /// What went wrong, in plain words.
  final String message;

  /// What the player can do about it, if there is something.
  final String? hint;

  /// Whether the fix is giving the app access to other apps' data in macOS's
  /// Privacy & Security settings. The UI then offers a button that opens them.
  final bool needsMacAccess;

  /// Whether [error] is the OS refusing access ("Operation not permitted" or
  /// "Permission denied"), as opposed to a missing file or a full disk.
  static bool isAccessDenied(FileSystemException error) {
    final int? code = error.osError?.errorCode;
    // EPERM (1) is what macOS's privacy protection returns; EACCES (13) is
    // ordinary file permissions. Both mean "you may not", not "not there".
    return code == 1 || code == 13;
  }

  /// Runs [action] on [path], turning an access refusal into
  /// [SaveException.macAccessDenied] on macOS ([onMac] overrides the OS check
  /// in tests). Other errors pass through.
  static Future<T> guardAccess<T>(
    String path,
    Future<T> Function() action, {
    bool? onMac,
  }) async {
    try {
      return await action();
    } on FileSystemException catch (error) {
      if ((onMac ?? Platform.isMacOS) && isAccessDenied(error)) {
        throw SaveException.macAccessDenied(path);
      }
      rethrow;
    }
  }

  @override
  String toString() => hint == null ? message : '$message\n$hint';
}
