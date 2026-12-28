/// Widget tests for the screens, driven with real fixture saves.
///
/// Screenshots for the README are only taken on request, because golden
/// images differ slightly between machines and would make CI flaky:
///
/// ```sh
/// SCREENSHOTS=1 flutter test test/ui --update-goldens
/// ```
///
/// writes them to `docs/screenshots/`.
library;

import 'dart:io';

import 'package:fantasian_sge/main.dart';
import 'package:fantasian_sge/src/core/editor/slot_document.dart';
import 'package:fantasian_sge/src/core/save_loader.dart';
import 'package:fantasian_sge/src/core/save_locations.dart';
import 'package:fantasian_sge/src/core/save_models.dart';
import 'package:fantasian_sge/src/core/save_transfer.dart';
import 'package:fantasian_sge/src/core/update_checker.dart';
import 'package:fantasian_sge/src/ui/controllers/editor_controller.dart';
import 'package:fantasian_sge/src/ui/controllers/extract_controller.dart';
import 'package:fantasian_sge/src/ui/controllers/insert_controller.dart';
import 'package:fantasian_sge/src/ui/screens/editor_screen.dart';
import 'package:fantasian_sge/src/ui/screens/extract_screen.dart';
import 'package:fantasian_sge/src/ui/screens/insert_screen.dart';
import 'package:fantasian_sge/src/ui/theme/fantasian_theme.dart';
import 'package:fantasian_sge/src/ui/widgets/decor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/fixtures.dart';

/// Loads the bundled fonts so screenshots show real text, not test boxes.
///
/// Fonts only affect how screenshots look, never what the tests check, so a
/// font that cannot be found is skipped rather than failing every test.
Future<void> loadFonts() async {
  for (final (String family, String? file) in <(String, String?)>[
    ('Cinzel', 'assets/fonts/Cinzel.ttf'),
    ('Nunito', 'assets/fonts/Nunito.ttf'),
    ('MaterialIcons', _materialIconsPath()),
  ]) {
    if (file == null || !File(file).existsSync()) {
      continue;
    }
    final Uint8List bytes = File(file).readAsBytesSync();
    final FontLoader loader = FontLoader(family)
      ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

/// The Material icon font shipped with the Flutter SDK, or `null` if it
/// cannot be found.
///
/// Uses FLUTTER_ROOT when the flutter tool sets it; otherwise walks up from
/// the test runner (`<sdk>/bin/cache/artifacts/engine/<platform>/flutter_tester`)
/// until the SDK's `bin/cache` folder turns up.
String? _materialIconsPath() {
  const List<String> relative = <String>[
    'bin', 'cache', 'artifacts', 'material_fonts', 'MaterialIcons-Regular.otf',
  ];
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    return p.joinAll(<String>[root, ...relative]);
  }
  String dir = p.dirname(Platform.resolvedExecutable);
  while (p.dirname(dir) != dir) {
    final String candidate = p.joinAll(<String>[dir, ...relative]);
    if (File(candidate).existsSync()) {
      return candidate;
    }
    dir = p.dirname(dir);
  }
  return null;
}

/// Wraps [child] the way the app shell does.
Widget frame(Widget child, {Brightness brightness = Brightness.dark}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: brightness == Brightness.dark ? FantasianTheme.dark() : FantasianTheme.light(),
  home: Scaffold(body: SkyBackground(child: child)),
);

/// Saves a screenshot of the app to `docs/screenshots/[name]` when the
/// `SCREENSHOTS` environment variable is set.
Future<void> screenshot(String name) async {
  if (Platform.environment['SCREENSHOTS'] == null) {
    return;
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../docs/screenshots/$name'));
}

void main() {
  setUpAll(loadFonts);

  late Directory home;
  setUp(() async {
    home = await Directory.systemTemp.createTemp('fsge_home_');
  });
  tearDown(() async => home.delete(recursive: true));

  /// Locations that behave like a Mac whose FANTASIAN save is [home]'s.
  SaveLocations macLocations() =>
      SaveLocations(platform: 'macos', environment: <String, String>{'HOME': home.path});

  Directory macSaveFolder() => Directory(p.joinAll(<String>[
    home.path,
    'Library', 'Containers', 'com.mistwalkercorp.fantasian', 'Data', 'Library',
    'Application Support', 'FANTASIAN',
  ]));

  testWidgets('the app starts on the Extract tab', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FantasianSgeApp(
        // Never look at the real machine's saves from a test.
        locations: SaveLocations(platform: 'linux', environment: <String, String>{'HOME': home.path}),
        transfer: SaveTransfer(gameRunCheck: FakeGame().check),
        // GitHub is never contacted from a test.
        updateChecker: UpdateChecker(
          get: (Uri uri) async => (status: 200, body: '{"tag_name":"1.0.0","html_url":"https://example.test/r"}'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Apple Arcade to Steam'), findsOneWidget);
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('Source on GitHub'), findsOneWidget);
    expect(find.textContaining('You have the latest version'), findsOneWidget);
    expect(find.text('Buy me a Ko-fi'), findsOneWidget);
  });

  testWidgets('a newer release on GitHub badges the About tab and offers the download',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FantasianSgeApp(
        locations: SaveLocations(platform: 'linux', environment: <String, String>{'HOME': home.path}),
        transfer: SaveTransfer(gameRunCheck: FakeGame().check),
        updateChecker: UpdateChecker(
          platform: 'linux',
          get: (Uri uri) async => (
            status: 200,
            body: '{"tag_name":"9.0.0","html_url":"https://example.test/r","body":"- New things",'
                '"assets":[{"name":"FantasianSGE-9.0.0-x-linux-x64.tar.gz",'
                '"browser_download_url":"https://example.test/linux.tar.gz"}]}',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final Badge badge = tester.widget<Badge>(find.byType(Badge));
    expect(badge.isLabelVisible, isTrue);

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Version 9.0.0 is available'), findsOneWidget);
    expect(find.text('Download 9.0.0'), findsOneWidget);
    expect(find.text('Release notes'), findsOneWidget);
  });

  testWidgets('phone layout uses a bottom bar and fits the About tab', (WidgetTester tester) async {
    // An iPhone-sized window (logical points), as players will see it.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      FantasianSgeApp(
        // Never look at the real machine's saves from a test.
        locations: SaveLocations(platform: 'linux', environment: <String, String>{'HOME': home.path}),
        transfer: SaveTransfer(gameRunCheck: FakeGame().check),
        // GitHub is never contacted from a test.
        updateChecker: UpdateChecker(
          get: (Uri uri) async => (status: 200, body: '{"tag_name":"1.0.0","html_url":"https://example.test/r"}'),
        ),
      ),
    );
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull); // no overflow errors

    // Images decode asynchronously; let them finish before the screenshot.
    await tester.runAsync(() async {
      for (final Element element in find.byType(Image).evaluate()) {
        if (element.widget case final Image image) {
          await precacheImage(image.image, element);
        }
      }
    });
    await tester.pumpAndSettle();
    await screenshot('about_phone_dark.png');
  });

  testWidgets('extract: a Mac that blocks the save folder explains how to allow it',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // macOS 27 refuses the folder without asking: "Operation not permitted".
    final ExtractController controller = ExtractController(
      locations: SaveLocations(
        platform: 'macos',
        environment: <String, String>{'HOME': home.path},
        listDirectory: (String path) => throw FileSystemException(
          'Directory listing failed',
          path,
          const OSError('Operation not permitted', 1),
        ),
      ),
    );
    await tester.runAsync(controller.discover);
    await tester.pumpWidget(frame(ExtractScreen(controller: controller)));
    await tester.pumpAndSettle();

    expect(find.text('Open Privacy & Security'), findsOneWidget);
    expect(find.textContaining('not letting FantasianSGE read'), findsWidgets);
    // It no longer pretends the game has never saved.
    expect(find.text('Use this Mac\'s save'), findsNothing);
  });

  testWidgets('extract: loads this Mac\'s save and lists its slots', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ExtractController controller = ExtractController(locations: macLocations());
    await tester.runAsync(() async {
      await writeArcadeDatabase(macSaveFolder());
      await controller.discover();
      await controller.loadMacSave();
    });
    await tester.pumpWidget(frame(ExtractScreen(controller: controller)));
    await tester.pumpAndSettle();

    expect(find.text('Autosave'), findsOneWidget);
    expect(find.text('Slot 10'), findsOneWidget);
    expect(find.textContaining('35,868 G'), findsOneWidget);
    await screenshot('extract_dark.png');
  });

  testWidgets('extract: merging into a Steam save marks the slots it replaces', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final ExtractController controller = ExtractController(locations: macLocations());
    await tester.runAsync(() async {
      await writeArcadeDatabase(macSaveFolder());
      // An existing Steam save with the autosave and Slot 7.
      final String root = p.join(home.path, 'root.json');
      final String json = SaveTransfer()
          .buildSteamRoot(
            LoadedSave(
              origin: SaveOrigin.appleArcade,
              sourceDescription: 'steam',
              records: <SaveRecord>[
                SaveRecord(
                  path: 'Data/GameData0.json',
                  plaintext: makeSlot(playSeconds: 7200, money: 1200, mapId: 'NewTownEn', date: '2026/12/01 20:15:03'),
                ),
                SaveRecord(
                  path: 'Data/GameData7.json',
                  plaintext: makeSlot(playSeconds: 9000, money: 2400, mapId: 'NewTownEn', date: '2026/12/02 22:40:11'),
                ),
              ],
            ),
            <String>{'Data/GameData0.json', 'Data/GameData7.json'},
          )
          .json;
      await File(root).writeAsString(json);
      await controller.discover();
      await controller.loadMacSave();
      await controller.setMerge(true);
      await controller.loadTemplate(root);
    });
    await tester.pumpWidget(frame(ExtractScreen(controller: controller), brightness: Brightness.light));
    await tester.pumpAndSettle();

    expect(controller.willReplace, <String>{'Data/GameData0.json'});
    expect(find.text('replaced'), findsOneWidget);
    await screenshot('extract_merge_light.png');
  });

  testWidgets('editor: typed edits are saved over the opened root.json, with a backup',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final String root = p.join(home.path, 'root.json');
    final EditorController controller = EditorController(
      locations: SaveLocations(platform: 'linux', environment: <String, String>{'HOME': home.path}),
    );
    LoadedSave? sentToInsert;
    await tester.runAsync(() async {
      final String json = SaveTransfer()
          .buildSteamRoot(
            LoadedSave(origin: SaveOrigin.appleArcade, sourceDescription: 'fixture', records: arcadeSlots),
            arcadeSlots.map((SaveRecord r) => r.path).toSet(),
          )
          .json;
      await File(root).writeAsString(json);
      await controller.loadSteamRoot(root);
    });
    await tester.pumpWidget(
      frame(EditorScreen(controller: controller, onSendToInsert: (LoadedSave s) => sentToInsert = s)),
    );
    await tester.pumpAndSettle();

    // The autosave opens first; type new gil and a new potion count.
    expect(find.text('Edit Autosave'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Gil'), '7777777');
    await tester.enterText(find.widgetWithText(TextField, 'Count').first, '99');
    await tester.pumpAndSettle();
    expect(controller.totalChanges, 2);
    expect(find.text('was 35,868'), findsOneWidget);
    // Story items are shown but locked.
    await tester.tap(find.text('Key items'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await tester.tap(find.text('Recovery'));
    await tester.pumpAndSettle();
    await screenshot('editor_dark.png');

    // On Linux there is no Apple Arcade game to send to.
    expect(find.text('Put into Apple Arcade…'), findsNothing);
    controller.sendToInsert((LoadedSave s) => sentToInsert = s);
    expect(sentToInsert?.origin, SaveOrigin.edited);

    await tester.runAsync(controller.saveOverOpened);
    await tester.pumpAndSettle();
    expect(controller.error, isNull);
    expect(find.textContaining('Saved over root.json'), findsOneWidget);
    expect(controller.totalChanges, 0);

    // On disk: the edit is there, encrypted, and a backup of the old file sits beside it.
    final LoadedSave saved = (await tester.runAsync(() => SaveLoader().loadSteamFile(root)))!;
    expect(saved.origin, SaveOrigin.neoDimension);
    final SlotDocument autosave =
        SlotDocument.parse(saved.records.firstWhere((SaveRecord r) => r.slotNumber == 0));
    expect(autosave.money, 7777777);
    expect(autosave.itemById('Item_Recover_PotionS')?.count, 99);
    expect(
      home.listSync().whereType<File>().where((File f) => p.basename(f.path).startsWith('root.json.backup_')),
      hasLength(1),
    );
  });

  testWidgets('insert: guided procedure walks through every step', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The game is closed while the procedure prepares, then opened for the
    // swaps, exactly as a player would do it.
    final FakeGame game = FakeGame();
    final InsertController controller = InsertController(
      locations: macLocations(),
      transfer: SaveTransfer(gameRunCheck: game.check),
    );
    await tester.runAsync(() async {
      await writeArcadeDatabase(macSaveFolder());
      // A Steam save holding two slots, one of which replaces a Mac slot.
      final String root = p.join(home.path, 'root.json');
      final LoadedSave macSave = await SaveLoader().loadFolder(macSaveFolder().path);
      final String json = SaveTransfer()
          .buildSteamRoot(macSave, <String>{'Data/GameData2.json', 'Data/GameData10.json'})
          .json;
      await File(root).writeAsString(json);
      await controller.discover();
      await controller.loadSteam(root);
    });
    await tester.pumpWidget(frame(InsertScreen(controller: controller), brightness: Brightness.light));
    await tester.pumpAndSettle();
    expect(find.text('replaces Mac slot'), findsNWidgets(2));

    await tester.runAsync(controller.startGuided);
    await tester.pumpAndSettle();
    expect(find.text('Game is on the main menu'), findsOneWidget);
    await screenshot('insert_guided_light.png');

    game.running = true; // the player starts FANTASIAN
    await tester.runAsync(controller.advanceGuided); // swap in
    await tester.pumpAndSettle();
    expect(controller.error, isNull);
    expect(find.text('Slot is loaded'), findsOneWidget);
    await screenshot('insert_guided_loaded_light.png');

    await tester.runAsync(controller.advanceGuided); // swap back
    await tester.runAsync(controller.advanceGuided); // finish
    await tester.pumpAndSettle();
    expect(controller.error, isNull);
    expect(find.textContaining('The save now belongs to this Mac'), findsOneWidget);
    await screenshot('insert_done_light.png');
    // This Mac's own files are back in place after the procedure.
    expect(controller.macSave?.records, hasLength(4));
  });
}
