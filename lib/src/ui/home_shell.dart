/// The app's frame: a navigation rail on wide windows, a bottom bar on
/// phones, and the three tabs.
library;

import 'package:material_ui/material_ui.dart';

import '../core/save_locations.dart';
import '../core/save_models.dart';
import '../core/save_transfer.dart';
import '../core/update_checker.dart';
import 'controllers/editor_controller.dart';
import 'controllers/extract_controller.dart';
import 'controllers/insert_controller.dart';
import 'controllers/update_controller.dart';
import 'screens/about_screen.dart';
import 'screens/editor_screen.dart';
import 'screens/extract_screen.dart';
import 'screens/insert_screen.dart';
import 'widgets/decor.dart';

/// Hosts the Extract, Insert, Edit and About tabs.
class HomeShell extends StatefulWidget {
  /// Creates the shell. [locations] and [transfer] default to the real
  /// machine; tests pass stand-ins so they never touch a real save.
  const HomeShell({this.locations, this.transfer, this.updateChecker, super.key});

  /// Where to look for saves.
  final SaveLocations? locations;

  /// The transfer service (and with it, how the game process is detected).
  final SaveTransfer? transfer;

  /// The GitHub update check; the real one when `null`.
  final UpdateChecker? updateChecker;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// Width above which the rail layout is used.
  static const double _wideLayoutBreakpoint = 720;

  int _index = 0;

  // The shell owns both controllers so a tab's state (a loaded save, a guided
  // insert in progress) lives exactly as long as the window does.
  late final ExtractController _extract = ExtractController(
    locations: widget.locations,
    transfer: widget.transfer,
  );
  late final InsertController _insert = InsertController(
    locations: widget.locations,
    transfer: widget.transfer,
  );
  late final EditorController _editor = EditorController(
    locations: widget.locations,
    transfer: widget.transfer,
  );

  late final UpdateController _updates = UpdateController(widget.updateChecker ?? UpdateChecker());

  /// Position of the Insert tab, where "Put into Apple Arcade…" goes.
  static const int _insertTab = 1;

  /// Position of the About tab, which shows update details.
  static const int _aboutTab = 3;

  @override
  void initState() {
    super.initState();
    _extract.discover();
    _insert.discover();
    _editor.discover();
    // Once per launch. A failure only shows on the About tab, never as a
    // popup: being offline is not something to interrupt the player for.
    _updates.check();
  }

  @override
  void dispose() {
    _extract.dispose();
    _insert.dispose();
    _editor.dispose();
    _updates.dispose();
    super.dispose();
  }

  static const List<(IconData, IconData, String)> _destinations = <(IconData, IconData, String)>[
    (Icons.upload_outlined, Icons.upload, 'Extract'),
    (Icons.download_outlined, Icons.download, 'Insert'),
    (Icons.edit_note_outlined, Icons.edit_note, 'Edit'),
    (Icons.info_outline, Icons.info, 'About'),
  ];

  /// [icon], with a dot on the About tab while an update is available. Built
  /// per destination so only that tab rebuilds when the check finishes.
  Widget _badged(IconData icon, String label) {
    if (label != _destinations[_aboutTab].$3) {
      return Icon(icon);
    }
    return ListenableBuilder(
      listenable: _updates,
      builder: (BuildContext context, Widget? _) => Badge(
        isLabelVisible: _updates.available != null,
        child: Icon(icon),
      ),
    );
  }

  /// Gives an edited save to the Insert tab and switches to it.
  void _sendToInsert(LoadedSave edited) {
    _insert.useEditedSave(edited);
    setState(() => _index = _insertTab);
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack keeps each tab's state (loaded saves, a guided insert in
    // progress) while the player switches tabs.
    final Widget pages = SkyBackground(
      child: IndexedStack(
        index: _index,
        children: <Widget>[
          ExtractScreen(controller: _extract),
          InsertScreen(controller: _insert),
          EditorScreen(controller: _editor, onSendToInsert: _sendToInsert),
          AboutScreen(updates: _updates),
        ],
      ),
    );

    final bool wide = MediaQuery.sizeOf(context).width >= _wideLayoutBreakpoint;
    if (!wide) {
      return Scaffold(
        body: pages,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (int value) => setState(() => _index = value),
          destinations: <NavigationDestination>[
            for (final (IconData icon, IconData selected, String label) in _destinations)
              NavigationDestination(
                icon: _badged(icon, label),
                selectedIcon: _badged(selected, label),
                label: label,
              ),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: <Widget>[
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (int value) => setState(() => _index = value),
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 20),
              child: Image.asset('assets/brand/logo.png', width: 56, height: 56),
            ),
            destinations: <NavigationRailDestination>[
              for (final (IconData icon, IconData selected, String label) in _destinations)
                NavigationRailDestination(
                  icon: _badged(icon, label),
                  selectedIcon: _badged(selected, label),
                  label: Text(label),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: pages),
        ],
      ),
    );
  }
}
