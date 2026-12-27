/// Checks GitHub for a newer release of FantasianSGE.
///
/// One unauthenticated GET to GitHub's "latest release" endpoint. Nothing
/// about the player or their saves is sent; GitHub sees only the request
/// itself. Every failure (offline, rate-limited, no releases yet) ends as a
/// result the UI can show, never an exception.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'constants.dart';
import 'json_reading.dart';

/// A release version such as `1.2.0`, comparable by its numeric parts.
final class AppVersion implements Comparable<AppVersion> {
  /// Creates a version from its parts.
  const AppVersion(this.major, this.minor, this.patch);

  /// Parses `1.2.0` or `v1.2.0` (GitHub tags come both ways). A missing part
  /// counts as zero (`1.2` is `1.2.0`). Anything after `-` or `+` (pre-release
  /// or build metadata) is ignored. Returns `null` for text that is not a
  /// version.
  static AppVersion? tryParse(String text) {
    final RegExpMatch? match = RegExp(r'^[vV]?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:[-+].*)?$')
        .firstMatch(text.trim());
    if (match == null) {
      return null;
    }
    int part(int group) => int.parse(match.group(group) ?? '0');
    return AppVersion(part(1), part(2), part(3));
  }

  /// Major part.
  final int major;

  /// Minor part.
  final int minor;

  /// Patch part.
  final int patch;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) {
      return major.compareTo(other.major);
    }
    if (minor != other.minor) {
      return minor.compareTo(other.minor);
    }
    return patch.compareTo(other.patch);
  }

  /// Whether this version is newer than [other].
  bool isNewerThan(AppVersion other) => compareTo(other) > 0;

  @override
  String toString() => '$major.$minor.$patch';
}

/// The outcome of a check.
sealed class UpdateCheckResult {
  const UpdateCheckResult();
}

/// A newer release exists.
final class UpdateAvailable extends UpdateCheckResult {
  /// Creates the result.
  const UpdateAvailable({
    required this.version,
    required this.releasePage,
    this.download,
    this.notes,
  });

  /// The newer version.
  final AppVersion version;

  /// The release's page on GitHub.
  final Uri releasePage;

  /// The download for this platform, when the release has one.
  final Uri? download;

  /// The release notes, as written on GitHub (Markdown).
  final String? notes;
}

/// The running version is the newest (or newer, for a development build).
final class UpToDate extends UpdateCheckResult {
  /// Creates the result.
  const UpToDate(this.latest);

  /// The newest published version.
  final AppVersion latest;
}

/// The check could not be made.
final class UpdateCheckFailed extends UpdateCheckResult {
  /// Creates the result with a player-facing [reason].
  const UpdateCheckFailed(this.reason);

  /// Why, in plain words.
  final String reason;
}

/// Fetches [uri] and returns the HTTP status and body. Replaced in tests.
typedef HttpGet = Future<({int status, String body})> Function(Uri uri);

/// Asks GitHub whether a newer FantasianSGE exists.
final class UpdateChecker {
  /// Creates a checker comparing against [current] (defaults to this build)
  /// for [platform] (defaults to this OS). [get] defaults to a real request.
  UpdateChecker({AppVersion? current, String? platform, HttpGet? get})
    : current = current ?? AppVersion.tryParse(AppInfo.version) ?? const AppVersion(0, 0, 0),
      _platform = platform ?? Platform.operatingSystem,
      _get = get ?? _httpGet;

  /// The version this build reports.
  final AppVersion current;

  final String _platform;
  final HttpGet _get;

  /// How long to wait for GitHub before giving up.
  static const Duration timeout = Duration(seconds: 10);

  /// Runs the check.
  Future<UpdateCheckResult> check() async {
    final ({int status, String body}) response;
    try {
      response = await _get(AppLinks.latestReleaseApi).timeout(timeout);
    } on TimeoutException {
      return const UpdateCheckFailed('GitHub did not answer in time.');
    } on SocketException {
      return const UpdateCheckFailed('No internet connection.');
    } on HttpException {
      return const UpdateCheckFailed('The connection to GitHub failed.');
    } on HandshakeException {
      return const UpdateCheckFailed('A secure connection to GitHub could not be made.');
    }

    switch (response.status) {
      case 200:
        break;
      case 404:
        return const UpdateCheckFailed('No release has been published yet.');
      case 403 || 429:
        return const UpdateCheckFailed('GitHub is limiting requests; try again later.');
      default:
        return UpdateCheckFailed('GitHub answered with an error (${response.status}).');
    }

    final JsonMap release;
    try {
      release = decodeJsonObject(response.body, what: 'GitHub\'s answer');
    } on Object {
      return const UpdateCheckFailed('GitHub\'s answer could not be read.');
    }
    final AppVersion? latest = switch (release['tag_name']) {
      final String tag => AppVersion.tryParse(tag),
      _ => null,
    };
    final Uri? page = switch (release['html_url']) {
      final String url => Uri.tryParse(url),
      _ => null,
    };
    if (latest == null || page == null) {
      return const UpdateCheckFailed('The latest release on GitHub has no version number.');
    }
    if (!latest.isNewerThan(current)) {
      return UpToDate(latest);
    }
    return UpdateAvailable(
      version: latest,
      releasePage: page,
      download: _downloadFor(release['assets']),
      notes: optionalString(release['body']),
    );
  }

  /// The asset for this platform, matched by the names the scripts in
  /// `tool/` give their archives. iOS has none (the Simulator build is not
  /// for players), so it gets the release page.
  Uri? _downloadFor(Object? assets) {
    final bool Function(String name)? matches = switch (_platform) {
      'macos' => (String n) => n.contains('-macos') && n.endsWith('.zip') && !n.contains('-skia'),
      'windows' => (String n) => n.contains('-windows-') && n.endsWith('.zip'),
      'linux' => (String n) => n.contains('-linux-') && n.endsWith('.tar.gz'),
      _ => null,
    };
    if (matches == null || assets is! List<Object?>) {
      return null;
    }
    for (final Object? asset in assets) {
      if (asset case {'name': final String name, 'browser_download_url': final String url}
          when matches(name)) {
        return Uri.tryParse(url);
      }
    }
    return null;
  }

  /// A real GET with the headers GitHub's API asks for.
  static Future<({int status, String body})> _httpGet(Uri uri) async {
    final HttpClient client = HttpClient()..connectionTimeout = timeout;
    try {
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        // GitHub rejects API requests without a User-Agent.
        ..set(HttpHeaders.userAgentHeader, '${AppInfo.name}/${AppInfo.version}');
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      return (status: response.statusCode, body: body);
    } finally {
      client.close();
    }
  }
}
