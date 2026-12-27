/// A readable, editable view of one save slot.
///
/// A slot is an indented JSON object with parallel `keys` and `values`
/// lists; each value is a section (`GameSystemInfo`, `Inventory`,
/// `PlayerStatus`...) serialised again as compact JSON text. This file reads
/// the fields the editor offers and writes changes back through [JsonPatch],
/// so every section and value that is not edited stays exactly as the game
/// wrote it.
library;

import 'dart:convert';

import '../json_reading.dart';
import '../save_exception.dart';
import '../save_models.dart';
import 'item_catalog.dart';
import 'json_patch.dart';

/// The largest value the game's counters can hold: they are C# `int`s, and a
/// larger number would overflow when the game reads it.
const int maxSaveInt = 2147483647;

/// Section names inside a slot.
abstract final class SlotSections {
  /// Gil, play time, location and world flags.
  static const String systemInfo = 'GameSystemInfo';

  /// Per-character EXP, HP, MP, skill points and equipment.
  static const String playerStatus = 'PlayerStatus';

  /// Which characters are in the active party.
  static const String playerParty = 'PlayerParty';

  /// Item counts.
  static const String inventory = 'Inventory';
}

/// One party member's editable numbers.
final class CharacterStats {
  /// Creates the stats for the entry at [index] in `PlayerStatus._items`.
  const CharacterStats({
    required this.index,
    required this.characterId,
    required this.exp,
    required this.growthPoints,
    required this.inActiveParty,
    this.weaponKind,
  });

  /// Position in `PlayerStatus._items`, used to address the entry.
  final int index;

  /// The game's ID, e.g. `PC001`.
  final String characterId;

  /// Total experience. The game works out the level from it.
  final int exp;

  /// Unspent skill points for the skill board (`_growthPoint`).
  final int growthPoints;

  /// Whether the character is in the active party.
  final bool inActiveParty;

  /// Kind of the equipped weapon (`Sword`, `Wand`...), to tell members apart.
  final String? weaponKind;

  /// A label such as `PC001 · Sword`.
  String get label => weaponKind == null ? characterId : '$characterId · $weaponKind';
}

/// One inventory entry.
final class InventoryEntry {
  /// Creates an entry at [index] in `itemTable.valueList`.
  const InventoryEntry({
    required this.index,
    required this.itemId,
    required this.count,
    required this.raw,
  });

  /// Position in `itemTable.valueList` (and `keyList`).
  final int index;

  /// The item's ID.
  final String itemId;

  /// How many the party holds.
  final int count;

  /// The whole entry as the game stored it (`itemId`, `count`, `newType`...),
  /// used as the template when this item is added to another slot.
  final JsonMap raw;

  /// The entry's category.
  ItemCategory get category => ItemCatalog.categoryOf(itemId);
}

/// The changes the player has made to one slot. Each map holds only values
/// that differ from the slot as loaded.
final class SlotEdits {
  /// New gil, or `null` to keep it.
  int? money;

  /// New EXP by character ID.
  final Map<String, int> exp = <String, int>{};

  /// New unspent skill points by character ID.
  final Map<String, int> growthPoints = <String, int>{};

  /// New counts by item ID, for items already in the slot.
  final Map<String, int> itemCounts = <String, int>{};

  /// Items to add: the entry to copy (from another slot) and its count.
  final Map<String, ({JsonMap template, int count})> addedItems =
      <String, ({JsonMap template, int count})>{};

  /// Whether anything is changed.
  bool get isEmpty =>
      money == null &&
      exp.isEmpty &&
      growthPoints.isEmpty &&
      itemCounts.isEmpty &&
      addedItems.isEmpty;

  /// How many separate values are changed, for the summary line.
  int get changeCount =>
      (money == null ? 0 : 1) +
      exp.length +
      growthPoints.length +
      itemCounts.length +
      addedItems.length;
}

/// The parsed slot.
final class SlotDocument {
  SlotDocument._(
    this.record,
    this._sectionNames,
    this._sectionTexts, {
    required this.money,
    required this.characters,
    required this.items,
  });

  /// Reads [record]. Throws [SaveException] when a section the editor needs
  /// is missing or has an unexpected shape.
  factory SlotDocument.parse(SaveRecord record) {
    final JsonMap root = decodeJsonObject(record.plaintext, what: record.fileLabel);
    final List<Object?> keys = requireList(root['keys'], what: '${record.fileLabel} keys');
    final List<Object?> values = requireList(root['values'], what: '${record.fileLabel} values');
    if (keys.length != values.length) {
      throw SaveException('${record.fileLabel} has mismatched keys and values.');
    }
    final List<String> names = <String>[
      for (final Object? key in keys) requireString(key, what: 'A section name'),
    ];
    final List<String> texts = <String>[
      for (final Object? value in values) requireString(value, what: 'A section'),
    ];

    JsonMap section(String name) {
      final int index = names.indexOf(name);
      if (index < 0) {
        throw SaveException('${record.fileLabel} has no $name section.');
      }
      return decodeJsonObject(texts[index], what: '$name in ${record.fileLabel}');
    }

    final JsonMap system = section(SlotSections.systemInfo);
    final JsonMap status = section(SlotSections.playerStatus);
    final JsonMap party = section(SlotSections.playerParty);
    final JsonMap inventory = section(SlotSections.inventory);

    final Set<String> active = <String>{
      for (final Object? unit in requireList(party['_units'], what: 'Party members'))
        if (unit case {'active': true, 'characterId': final String id}) id,
    };

    final List<Object?> members = requireList(status['_items'], what: 'Characters');
    final List<CharacterStats> characters = <CharacterStats>[
      for (int i = 0; i < members.length; i++)
        _character(i, requireMap(members[i], what: 'A character'), active),
    ];

    final JsonMap table = requireMap(inventory['itemTable'], what: 'The item table');
    final List<Object?> itemIds = requireList(table['keyList'], what: 'Item IDs');
    final List<Object?> entries = requireList(table['valueList'], what: 'Item entries');
    if (itemIds.length != entries.length) {
      throw SaveException('${record.fileLabel} has mismatched item lists.');
    }
    final List<InventoryEntry> items = <InventoryEntry>[
      for (int i = 0; i < entries.length; i++)
        _item(i, requireMap(entries[i], what: 'An item'), requireString(itemIds[i], what: 'An item ID')),
    ];

    return SlotDocument._(
      record,
      names,
      texts,
      money: _int(system['_money'], 'Gil'),
      characters: characters,
      items: items,
    );
  }

  /// The slot as loaded.
  final SaveRecord record;

  /// Section names, in the slot's order.
  final List<String> _sectionNames;

  /// Section texts exactly as stored, parallel to [_sectionNames].
  final List<String> _sectionTexts;

  /// Gil.
  final int money;

  /// The party, in the order the save lists them.
  final List<CharacterStats> characters;

  /// The inventory, in the order the save lists it.
  final List<InventoryEntry> items;

  /// The inventory entry for [itemId], if the slot has one.
  InventoryEntry? itemById(String itemId) {
    for (final InventoryEntry entry in items) {
      if (entry.itemId == itemId) {
        return entry;
      }
    }
    return null;
  }

  /// Returns the slot with [edits] applied, as a new [SaveRecord].
  ///
  /// Only the edited values change; every other character of the slot stays
  /// as it was. The result is parsed again and checked against [edits] before
  /// it is returned, so a slot that would not read back correctly is never
  /// handed on.
  SaveRecord apply(SlotEdits edits) {
    _validate(edits);
    final List<String> texts = List<String>.of(_sectionTexts);

    void patch(String name, String Function(String text) change) {
      final int index = _sectionNames.indexOf(name);
      texts[index] = change(texts[index]);
    }

    if (edits.money case final int money) {
      patch(SlotSections.systemInfo, (String t) => JsonPatch.replace(t, <Object>['_money'], '$money'));
    }
    for (final CharacterStats character in characters) {
      final int? exp = edits.exp[character.characterId];
      final int? growth = edits.growthPoints[character.characterId];
      if (exp != null) {
        patch(
          SlotSections.playerStatus,
          (String t) => JsonPatch.replace(t, <Object>['_items', character.index, '_exp'], '$exp'),
        );
      }
      if (growth != null) {
        patch(
          SlotSections.playerStatus,
          (String t) => JsonPatch.replace(t, <Object>['_items', character.index, '_growthPoint'], '$growth'),
        );
      }
    }
    for (final MapEntry<String, int> change in edits.itemCounts.entries) {
      final InventoryEntry? entry = itemById(change.key);
      if (entry == null) {
        throw SaveException('${change.key} is not in ${record.fileLabel}.');
      }
      patch(
        SlotSections.inventory,
        (String t) => JsonPatch.replace(
          t,
          <Object>['itemTable', 'valueList', entry.index, 'count'],
          '${change.value}',
        ),
      );
    }
    for (final MapEntry<String, ({JsonMap template, int count})> added in edits.addedItems.entries) {
      // keyList and valueList are parallel, so both grow by one.
      final JsonMap entry = <String, Object?>{...added.value.template, 'count': added.value.count};
      patch(SlotSections.inventory, (String t) {
        final String withKey = JsonPatch.appendToArray(t, <Object>['itemTable', 'keyList'], jsonEncode(added.key));
        return JsonPatch.appendToArray(withKey, <Object>['itemTable', 'valueList'], jsonEncode(entry));
      });
    }

    // Put each changed section back into the slot's (indented) outer text.
    String plaintext = record.plaintext;
    for (int i = 0; i < texts.length; i++) {
      if (texts[i] != _sectionTexts[i]) {
        plaintext = JsonPatch.replace(plaintext, <Object>['values', i], jsonEncode(texts[i]));
      }
    }
    final SaveRecord result = SaveRecord(path: record.path, plaintext: plaintext);
    _verify(result, edits);
    return result;
  }

  /// Rejects values the game cannot hold, and edits that make no sense for
  /// this slot (adding an item it already has, changing a key item).
  void _validate(SlotEdits edits) {
    void check(String what, int value) {
      if (value < 0 || value > maxSaveInt) {
        throw SaveException('$what must be between 0 and $maxSaveInt.');
      }
    }

    if (edits.money case final int money) {
      check('Gil', money);
    }
    edits.exp.forEach((String id, int value) => check('$id EXP', value));
    edits.growthPoints.forEach((String id, int value) => check('$id skill points', value));
    for (final MapEntry<String, int> change in edits.itemCounts.entries) {
      check(change.key, change.value);
      if (!ItemCatalog.categoryOf(change.key).editable) {
        throw SaveException('${change.key} is a story item and cannot be edited.');
      }
    }
    for (final MapEntry<String, ({JsonMap template, int count})> added in edits.addedItems.entries) {
      check(added.key, added.value.count);
      if (itemById(added.key) != null) {
        throw SaveException('${added.key} is already in ${record.fileLabel}.');
      }
      if (!ItemCatalog.categoryOf(added.key).editable) {
        throw SaveException('${added.key} is a story item and cannot be added.');
      }
    }
  }

  /// Parses [result] again and checks every edit landed and nothing else in
  /// the sections the editor reads moved.
  void _verify(SaveRecord result, SlotEdits edits) {
    final SlotDocument back = SlotDocument.parse(result);
    bool ok = back.money == (edits.money ?? money) && back.characters.length == characters.length;
    for (int i = 0; ok && i < characters.length; i++) {
      final CharacterStats before = characters[i];
      final CharacterStats after = back.characters[i];
      ok = after.characterId == before.characterId &&
          after.exp == (edits.exp[before.characterId] ?? before.exp) &&
          after.growthPoints == (edits.growthPoints[before.characterId] ?? before.growthPoints);
    }
    ok = ok && back.items.length == items.length + edits.addedItems.length;
    for (int i = 0; ok && i < items.length; i++) {
      ok = back.items[i].itemId == items[i].itemId &&
          back.items[i].count == (edits.itemCounts[items[i].itemId] ?? items[i].count);
    }
    for (final MapEntry<String, ({JsonMap template, int count})> added in edits.addedItems.entries) {
      ok = ok && back.itemById(added.key)?.count == added.value.count;
    }
    if (!ok) {
      throw SaveException(
        'The edited ${record.fileLabel} did not read back as expected, so it was not used.',
      );
    }
  }

  static CharacterStats _character(int index, JsonMap entry, Set<String> active) {
    final String id = requireString(entry['_characterId'], what: 'A character ID');
    final String? weapon = switch (entry['_weapon']) {
      {'_itemId': final String itemId} => ItemCatalog.weaponKind(itemId),
      _ => null,
    };
    return CharacterStats(
      index: index,
      characterId: id,
      exp: _int(entry['_exp'], '$id EXP'),
      growthPoints: _int(entry['_growthPoint'], '$id skill points'),
      inActiveParty: active.contains(id),
      weaponKind: weapon,
    );
  }

  static InventoryEntry _item(int index, JsonMap entry, String itemId) => InventoryEntry(
    index: index,
    itemId: itemId,
    count: _int(entry['count'], '$itemId count'),
    raw: entry,
  );

  /// Reads a whole number that the game stores as a JSON integer.
  static int _int(Object? value, String what) {
    if (value is int) {
      return value;
    }
    throw SaveException('$what is not a whole number in this save.');
  }
}
