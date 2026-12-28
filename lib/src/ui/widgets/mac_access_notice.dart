/// Explains how to let the app read FANTASIAN's save on macOS, and opens the
/// settings page where that is done.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'section_card.dart';

/// System Settings > Privacy & Security > Full Disk Access.
///
/// Apps cannot ask for Full Disk Access themselves; the player has to switch
/// it on. On some macOS versions this link opens Privacy & Security rather
/// than the Full Disk Access list itself, so the steps name the list too.
final Uri fullDiskAccessSettings = Uri.parse(
  'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles',
);

/// Shown when macOS refuses access to FANTASIAN's app folder.
class MacAccessNotice extends StatelessWidget {
  /// Creates the notice. [onCheckAgain] re-runs the access check.
  const MacAccessNotice({required this.onCheckAgain, super.key});

  /// Checks access again (after the player changed the setting).
  final VoidCallback onCheckAgain;

  Future<void> _openSettings(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool opened = await launchUrl(fullDiskAccessSettings);
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Open System Settings > Privacy & Security > Full Disk Access.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const MessageBanner(
        tone: MessageTone.warning,
        message: 'macOS is not letting FantasianSGE read FANTASIAN\'s save.',
        detail:
            'FANTASIAN keeps its save inside its own app folder, which macOS protects. '
            'Newer versions of macOS block other apps from it without asking, so '
            'FantasianSGE needs Full Disk Access:\n'
            '1. Click "Open Privacy & Security", then Full Disk Access.\n'
            '2. Turn on FantasianSGE, or click + and add it from Applications. If macOS '
            'offers to limit access to specific folders or apps, you can choose those '
            'instead of all data.\n'
            '3. When macOS asks, let it quit FantasianSGE, then open it again.\n'
            'Builds without a developer certificate may need this again after an update.',
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          FilledButton.icon(
            onPressed: () => _openSettings(context),
            icon: const Icon(Icons.lock_open),
            label: const Text('Open Privacy & Security'),
          ),
          TextButton.icon(
            onPressed: onCheckAgain,
            icon: const Icon(Icons.refresh),
            label: const Text('Check again'),
          ),
        ],
      ),
    ],
  );
}
