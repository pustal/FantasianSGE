/// State and actions of the Edit tab.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../core/editor/item_catalog.dart';
import '../../core/editor/save_editing.dart';
import '../../core/editor/slot_document.dart';
import '../../core/json_reading.dart';
import '../../core/save_exception.dart';
import '../../core/save_loader.dart';
import '../../core/save_locations.dart';
import '../../core/save_models.dart';
import '../../core/save_transfer.dart';
import '../widgets/section_card.dart';
import 'task_controller.dart';

/// Drives the Edit tab: load a save, change values slot by slot, then save
/// the result or hand it to the Insert tab.
class EditorController extends TaskController {
  /// Creates the controller with injectable services (for tests).
  EditorController({
    SaveLoader? loader,
    SaveLocations? locations,
    SaveTransfer? transfer,
    SaveEditing? editing,
  }) : _loader = loader ?? SaveLoader(),
       _locations = locations ?? SaveLocations(),
       _transfer = transfer ?? SaveTransfer(),
       _editing = editing ?? SaveEditing();

  final SaveLoader _loader;
  final SaveLocations _locations;
  final SaveTransfer _transfer;
  final SaveEditing _editing;

  LoadedSave? _source;
  String? _sourceFile;
  String? _macFolder;
  MacSaveAccess _macAccess = MacSaveAccess.notMac;
  List<String> _steamRoots = const <String>[];
  String? _slotPath;
  final Map<String, SlotDocument> _documents = <String, SlotDocument>{};
  final Map<String, SlotEdits> _edits = <String, SlotEdits>{};
  ItemCategory _category = ItemCategory.recovery;
  String _query = '';

  /// The save as loaded (before any edits).
  LoadedSave? get source => _source;

  /// This Mac's Apple Arcade save folder, if there is one and it may be read.
  String? get macFolder => _macFolder;

  /// Whether the Mac's save folder can be reached (see [MacSaveAccess]).
  MacSaveAccess get macAccess => _macAccess;

  /// Neo Dimension saves found on this machine (Windows / Linux).
  List<String> get steamRoots => _steamRoots;

  /// The slot being edited.
  String? get slotPath => _slotPath;

  /// The parsed slot being edited.
  SlotDocument? get document => _slotPath == null ? null : _documents[_slotPath];

  /// The edits to the slot being edited (empty when there are none).
  SlotEdits get slotEdits => _edits[_slotPath] ?? SlotEdits();

  /// Whether the slot at [path] has unsaved edits.
  bool isEdited(String path) => !(_edits[path]?.isEmpty ?? true);

  /// How many values are changed across every slot.
  int get totalChanges =>
      _edits.values.fold(0, (int sum, SlotEdits edits) => sum + edits.changeCount);

  /// Which item category the list shows.
  ItemCategory get category => _category;

  /// The item search text.
  String get query => _query;

  /// [path] as shown to the player.
  String displayPath(String path) => _locations.displayPath(path);

  /// Whether "save over the opened file" is possible: the save came from a
  /// `root.json` on disk. Not on iOS, where a picked file is a temporary copy.
  bool get canSaveOverOpened => _sourceFile != null && !Platform.isIOS;

  /// The opened `root.json`, when [canSaveOverOpened].
  String? get openedFile => _sourceFile;

  /// Whether the edited save can go to the Insert tab (macOS only, where the
  /// Apple Arcade game can receive it).
  bool get canSendToInsert => _locations.isMac;

  /// Looks for saves on this machine. Call once when the tab opens.
  Future<void> discover() async {
    _macAccess = _locations.macSaveAccess();
    _macFolder = _locations.macSaveFolder();
    if (_locations.canHostSteamSave) {
      _steamRoots = await _locations.steamRootFiles();
    }
    notifyListeners();
  }

  /// Opens this Mac's Apple Arcade save.
  Future<void> loadMacSave() async {
    final String? folder = _macFolder;
    if (folder != null) {
      await loadFolder(folder);
    }
  }

  /// Opens a save folder (Apple Arcade, or one holding a root.json).
  Future<void> loadFolder(String path) => runTask(() async {
    _setSource(await _loader.loadFolder(path), file: _rootJsonIn(path));
  });

  /// Opens picked files: a root.json, a zip, or database files.
  Future<void> loadFiles(List<String> paths) => runTask(() async {
    final LoadedSave save = await _loader.loadFiles(paths);
    final String? json = paths.where((String f) => p.extension(f).toLowerCase() == '.json').firstOrNull;
    _setSource(save, file: json);
  });

  /// Opens a Neo Dimension root.json found on this machine.
  Future<void> loadSteamRoot(String path) => runTask(() async {
    _setSource(await _loader.loadSteamFile(path), file: path);
  });

  /// Chooses the slot to edit.
  void selectSlot(String path) {
    if (_documents.containsKey(path)) {
      _slotPath = path;
      _query = '';
      notifyListeners();
    }
  }

  /// Chooses the item category to list.
  void setCategory(ItemCategory category) {
    _category = category;
    notifyListeners();
  }

  /// Filters the item list by name or ID.
  void setQuery(String query) {
    _query = query.trim();
    notifyListeners();
  }

  /// The items of the current slot in the chosen category matching the
  /// search, including items added in this session.
  List<InventoryEntry> visibleItems() {
    final SlotDocument? doc = document;
    if (doc == null) {
      return const <InventoryEntry>[];
    }
    final String q = _query.toLowerCase();
    bool matches(String id) =>
        q.isEmpty ||
        id.toLowerCase().contains(q) ||
        ItemCatalog.displayName(id).toLowerCase().contains(q);
    return <InventoryEntry>[
      for (final InventoryEntry entry in doc.items)
        if (entry.category == _category && matches(entry.itemId)) entry,
      for (final MapEntry<String, ({JsonMap template, int count})> added in slotEdits.addedItems.entries)
        if (ItemCatalog.categoryOf(added.key) == _category && matches(added.key))
          InventoryEntry(index: -1, itemId: added.key, count: added.value.count, raw: added.value.template),
    ];
  }

  /// Item IDs that appear in other slots of this save but not in the current
  /// one, in editable categories: what "Add an item" offers. Only these can
  /// be added, because the save is the only place the app learns what an
  /// item's entry looks like.
  List<String> addableItems() {
    final SlotDocument? doc = document;
    if (doc == null) {
      return const <String>[];
    }
    final Set<String> present = <String>{
      for (final InventoryEntry entry in doc.items) entry.itemId,
      ...slotEdits.addedItems.keys,
    };
    return _knownItems().keys
        .where((String id) => !present.contains(id) && ItemCatalog.categoryOf(id).editable)
        .toList()
      ..sort((String a, String b) => ItemCatalog.displayName(a).compareTo(ItemCatalog.displayName(b)));
  }

  /// Sets gil; `null` (or the original value) undoes the edit.
  void setMoney(int? value) => _edit((SlotEdits e, SlotDocument doc) {
    e.money = value == doc.money ? null : value;
  });

  /// Sets a character's EXP; `null` (or the original value) undoes the edit.
  void setExp(CharacterStats character, int? value) => _edit((SlotEdits e, SlotDocument _) {
    _put(e.exp, character.characterId, value, character.exp);
  });

  /// Sets a character's unspent skill points; `null` (or the original value)
  /// undoes the edit.
  void setGrowthPoints(CharacterStats character, int? value) => _edit((SlotEdits e, SlotDocument _) {
    _put(e.growthPoints, character.characterId, value, character.growthPoints);
  });

  /// Sets an item's count. For an item added in this session it changes the
  /// count it will be added with.
  void setItemCount(InventoryEntry entry, int? value) => _edit((SlotEdits e, SlotDocument _) {
    final ({JsonMap template, int count})? added = e.addedItems[entry.itemId];
    if (added != null) {
      if (value != null) {
        e.addedItems[entry.itemId] = (template: added.template, count: value);
      }
      return;
    }
    _put(e.itemCounts, entry.itemId, value, entry.count);
  });

  /// Adds [itemId] (from [addableItems]) to the slot with a count of one.
  void addItem(String itemId) => _edit((SlotEdits e, SlotDocument _) {
    final JsonMap? template = _knownItems()[itemId];
    if (template != null) {
      e.addedItems[itemId] = (template: template, count: 1);
      _category = ItemCatalog.categoryOf(itemId);
    }
  });

  /// Removes an item added in this session.
  void removeAddedItem(String itemId) => _edit((SlotEdits e, SlotDocument _) {
    e.addedItems.remove(itemId);
  });

  /// Throws away the edits to the current slot.
  void discardSlotEdits() {
    final String? path = _slotPath;
    if (path != null) {
      _edits.remove(path);
      notifyListeners();
    }
  }

  /// The whole save with every edit applied. Throws [SaveException] when an
  /// edit cannot be applied.
  LoadedSave editedSave() {
    final LoadedSave? save = _source;
    if (save == null) {
      throw const SaveException('Open a save first.');
    }
    return _editing.apply(save, _edits);
  }

  /// The edited save as Neo Dimension `root.json` bytes, for "Save as".
  Uint8List buildRootJson() {
    final LoadedSave? save = _source;
    if (save == null) {
      throw const SaveException('Open a save first.');
    }
    final String json = _editing.buildSteamRoot(editedSave(), originalOrigin: save.origin).json;
    return Uint8List.fromList(utf8.encode(json));
  }

  /// Reports a successful "Save as" to [path].
  void reportSaved(String path) {
    report(
      ResultMessage(
        MessageTone.success,
        'Saved the edited root.json',
        detail:
            '${displayPath(path)}\n\nClose Neo Dimension, back up its root.json, and put '
            'this one in its place. Load the slot to check your changes.',
      ),
    );
    notifyListeners();
  }

  /// Writes the edited save over the `root.json` it was opened from, keeping
  /// a backup beside it, then reloads it so further edits start from disk.
  Future<void> saveOverOpened() => runTask(() async {
    final String? file = _sourceFile;
    final LoadedSave? save = _source;
    if (file == null || save == null || !canSaveOverOpened) {
      throw const SaveException('This save was not opened from a root.json file.');
    }
    final String json = _editing.buildSteamRoot(editedSave(), originalOrigin: save.origin).json;
    final String backup = await _transfer.installSteamRoot(file, json);
    _setSource(await _loader.loadSteamFile(file), file: file, keepSlot: true);
    report(
      ResultMessage(
        MessageTone.success,
        'Saved over ${p.basename(file)}',
        detail:
            'Close the game before this, and load the slot to check your changes.\n'
            'The previous file is at ${displayPath(backup)}',
      ),
    );
  });

  /// Hands the edited save to [send] (the Insert tab), which puts it into the
  /// Apple Arcade game on this Mac.
  void sendToInsert(void Function(LoadedSave edited) send) {
    try {
      send(editedSave());
    } on Object catch (error) {
      showError(error);
    }
  }

  /// Runs [change] on the current slot's edits and drops them if they end up
  /// empty, so "edited" markers stay accurate.
  void _edit(void Function(SlotEdits edits, SlotDocument doc) change) {
    final String? path = _slotPath;
    final SlotDocument? doc = document;
    if (path == null || doc == null) {
      return;
    }
    final SlotEdits edits = _edits.putIfAbsent(path, SlotEdits.new);
    change(edits, doc);
    if (edits.isEmpty) {
      _edits.remove(path);
    }
    notifyListeners();
  }

  /// Records [value] for [key] in [map], or removes it when it is `null` or
  /// equal to [original].
  static void _put(Map<String, int> map, String key, int? value, int original) {
    if (value == null || value == original) {
      map.remove(key);
    } else {
      map[key] = value;
    }
  }

  /// Every inventory entry seen in any slot of the save, by item ID.
  Map<String, JsonMap> _knownItems() => <String, JsonMap>{
    for (final SlotDocument doc in _documents.values)
      for (final InventoryEntry entry in doc.items) entry.itemId: entry.raw,
  };

  /// The root.json inside [folder], if that is what the folder holds.
  String? _rootJsonIn(String folder) {
    final String candidate = p.join(folder, 'root.json');
    return File(candidate).existsSync() &&
            !File(p.join(folder, 'SaveDataEntity.sqlite')).existsSync()
        ? candidate
        : null;
  }

  /// Replaces the open save, parsing every slot so problems show at once.
  void _setSource(LoadedSave save, {String? file, bool keepSlot = false}) {
    final Map<String, SlotDocument> documents = <String, SlotDocument>{};
    final List<String> unreadable = <String>[];
    for (final SaveRecord record in save.records) {
      try {
        documents[record.path] = SlotDocument.parse(record);
      } on SaveException {
        unreadable.add(record.gameLabel);
      }
    }
    if (documents.isEmpty) {
      throw const SaveException('None of this save\'s slots can be edited.');
    }
    final String? previous = _slotPath;
    _source = save;
    _sourceFile = file;
    _documents
      ..clear()
      ..addAll(documents);
    _edits.clear();
    _slotPath = keepSlot && previous != null && documents.containsKey(previous)
        ? previous
        : _defaultSlot(save);
    if (unreadable.isNotEmpty) {
      report(
        ResultMessage(
          MessageTone.warning,
          'Some slots cannot be edited: ${unreadable.join(', ')}',
          detail: 'They are kept as they are when you save.',
        ),
      );
    }
  }

  /// The autosave if present, otherwise the first slot that parsed.
  String _defaultSlot(LoadedSave save) {
    final List<SaveRecord> readable =
        save.records.where((SaveRecord r) => _documents.containsKey(r.path)).toList();
    return readable.firstWhere((SaveRecord r) => r.slotNumber == 0, orElse: () => readable.first).path;
  }
}
