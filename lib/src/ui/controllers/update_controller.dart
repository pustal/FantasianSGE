/// Runs the GitHub update check and holds its result for the UI.
library;

import 'package:flutter/foundation.dart';

import '../../core/update_checker.dart';

/// The update check's state, shared by the About tab and its badge.
class UpdateController extends ChangeNotifier {
  /// Creates the controller around [checker].
  UpdateController(this._checker);

  final UpdateChecker _checker;
  UpdateCheckResult? _result;
  bool _checking = false;
  bool _disposed = false;

  /// The last result, or `null` before the first check finishes.
  UpdateCheckResult? get result => _result;

  /// Whether a check is running.
  bool get checking => _checking;

  /// The version this build reports.
  AppVersion get current => _checker.current;

  /// The newer release, when the last check found one.
  UpdateAvailable? get available => switch (_result) {
    final UpdateAvailable update => update,
    _ => null,
  };

  /// Asks GitHub for the latest release. Overlapping calls are ignored.
  Future<void> check() async {
    if (_checking) {
      return;
    }
    _checking = true;
    notifyListeners();
    final UpdateCheckResult result = await _checker.check();
    _checking = false;
    _result = result;
    // The app may have closed while the request was out.
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
