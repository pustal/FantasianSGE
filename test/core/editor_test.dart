import 'dart:convert';
import 'dart:io';

import 'package:fantasian_sge/src/core/editor/item_catalog.dart';
import 'package:fantasian_sge/src/core/editor/json_patch.dart';
import 'package:fantasian_sge/src/core/editor/save_editing.dart';
import 'package:fantasian_sge/src/core/editor/slot_document.dart';
import 'package:fantasian_sge/src/core/json_reading.dart';
import 'package:fantasian_sge/src/core/save_exception.dart';
import 'package:fantasian_sge/src/core/save_models.dart';
import 'package:fantasian_sge/src/core/steam_root.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';

/// The section texts of a slot, by name.
Map<String, String> sections(SaveRecord record) {
  final JsonMap root = decodeJsonObject(record.plaintext, what: 'slot');
  final List<Object?> keys = requireList(root['keys'], what: 'keys');
  final List<Object?> values = requireList(root['values'], what: 'values');
  return <String, String>{
    for (int i = 0; i < keys.length; i++)
      requireString(keys[i], what: 'key'): requireString(values[i], what: 'value'),
  };
}

void main() {
  group('JsonPatch', () {
    const String text = '{"a":{"x":4.9751200675964359,"b":[1, 2 ,{"c":"]}"}]},"d":[]}';

    test('replaces one value and leaves every other byte alone', () {
      final String out = JsonPatch.replace(text, <Object>['a', 'b', 1], '20');
      expect(out, '{"a":{"x":4.9751200675964359,"b":[1, 20 ,{"c":"]}"}]},"d":[]}');
    });

    test('finds values past strings that contain brackets', () {
      final JsonSpan span = JsonPatch.locate(text, <Object>['d']);
      expect(text.substring(span.start, span.end), '[]');
    });

    test('appends to empty and non-empty lists', () {
      expect(JsonPatch.appendToArray(text, <Object>['d'], '7'), endsWith('"d":[7]}'));
      expect(JsonPatch.appendToArray(text, <Object>['a', 'b'], '9'), contains('"]}"},9]'));
    });

    test('reports a missing path', () {
      expect(() => JsonPatch.locate(text, <Object>['a', 'zz']), throwsA(isA<SaveException>()));
      expect(() => JsonPatch.locate(text, <Object>['a', 'b', 5]), throwsA(isA<SaveException>()));
    });
  });

  group('ItemCatalog', () {
    test('sorts IDs into categories and keeps story items read-only', () {
      expect(ItemCatalog.categoryOf('Item_Recover_PotionS'), ItemCategory.recovery);
      expect(ItemCatalog.categoryOf('WpSword_OW_Nm01'), ItemCategory.weapon);
      expect(ItemCatalog.categoryOf('Item_Key_LeoaPendant01'), ItemCategory.key);
      expect(ItemCategory.key.editable, isFalse);
    });

    test('makes readable names', () {
      expect(ItemCatalog.displayName('Item_Recover_PotionS'), 'Potion S');
      expect(ItemCatalog.displayName('Acce_ResistCurse'), 'Resist Curse');
      expect(ItemCatalog.weaponKind('WpBoomer_OW_EhUlt_01'), 'Boomer');
    });
  });

  group('SlotDocument', () {
    final SaveRecord slot = arcadeSlots.first;

    test('reads gil, the party and the inventory', () {
      final SlotDocument doc = SlotDocument.parse(slot);
      expect(doc.money, 35368);
      expect(doc.characters.map((CharacterStats c) => c.label), <String>['PC001 · Sword', 'PC002 · Wand']);
      expect(doc.characters.first.inActiveParty, isTrue);
      expect(doc.itemById('Item_Recover_PotionS')?.count, 12);
    });

    test('applies edits and changes nothing else', () {
      final SlotDocument doc = SlotDocument.parse(slot);
      final SlotEdits edits = SlotEdits()
        ..money = 9999999
        ..exp['PC002'] = 123456
        ..growthPoints['PC001'] = 40
        ..itemCounts['Item_Recover_PotionS'] = 99
        ..addedItems['Item_Battle_Fire'] = (
          template: <String, Object?>{'itemId': 'Item_Battle_Fire', 'count': 5, 'newType': 3},
          count: 30,
        );
      final SaveRecord out = doc.apply(edits);

      final SlotDocument back = SlotDocument.parse(out);
      expect(back.money, 9999999);
      expect(back.characters[1].exp, 123456);
      expect(back.characters[0].growthPoints, 40);
      expect(back.itemById('Item_Recover_PotionS')?.count, 99);
      expect(back.itemById('Item_Battle_Fire')?.count, 30);

      final Map<String, String> before = sections(slot);
      final Map<String, String> after = sections(out);
      // Untouched sections are byte-identical...
      expect(after['PlayerParty'], before['PlayerParty']);
      expect(after['Date'], before['Date']);
      // ...and the C#-formatted float in an edited section survives.
      expect(after['GameSystemInfo'], contains('4.9751200675964359'));
      expect(
        after['GameSystemInfo'],
        before['GameSystemInfo']!.replaceFirst('"_money":35368', '"_money":9999999'),
      );
      // The outer text keeps its four-space indentation.
      expect(out.plaintext, startsWith('{\n    "keys": ['));
    });

    test('an empty edit returns the slot unchanged', () {
      expect(SlotDocument.parse(slot).apply(SlotEdits()).plaintext, slot.plaintext);
    });

    test('refuses values the game cannot hold and story items', () {
      final SlotDocument doc = SlotDocument.parse(slot);
      expect(() => doc.apply(SlotEdits()..money = -1), throwsA(isA<SaveException>()));
      expect(() => doc.apply(SlotEdits()..money = maxSaveInt + 1), throwsA(isA<SaveException>()));
      expect(
        () => doc.apply(SlotEdits()..itemCounts['Item_Key_LeoaPendant01'] = 5),
        throwsA(isA<SaveException>()),
      );
    });
  });

  group('SaveEditing', () {
    final LoadedSave save = LoadedSave(
      origin: SaveOrigin.appleArcade,
      sourceDescription: 'test',
      records: arcadeSlots,
    );

    test('edits one slot and carries the others over untouched', () {
      final LoadedSave edited = SaveEditing().apply(save, <String, SlotEdits>{
        'Data/GameData0.json': SlotEdits()..money = 1,
      });
      expect(edited.origin, SaveOrigin.edited);
      expect(SlotDocument.parse(edited.records[1]).money, 1);
      for (final int i in <int>[0, 2, 3]) {
        expect(identical(edited.records[i], arcadeSlots[i]), isTrue);
      }
    });

    test('keeps a Neo Dimension file\'s top-level fields', () {
      final SteamRootCodec codec = SteamRootCodec();
      final LoadedSave steam = codec.parse(
        codec.build(arcadeSlots, arcadeMetadata: const ArcadeRowMetadata(id: 'root.json', uuid: 'KEEP')).json,
        sourceDescription: 'steam',
      );
      final SaveEditing editing = SaveEditing();
      final LoadedSave edited = editing.apply(steam, <String, SlotEdits>{
        'Data/GameData1.json': SlotEdits()..money = 42,
      });
      final String json = editing.buildSteamRoot(edited, originalOrigin: SaveOrigin.neoDimension).json;
      expect(decodeJsonObject(json, what: 'root')['uuid'], 'KEEP');
      final LoadedSave back = codec.parse(json, sourceDescription: 'back');
      expect(SlotDocument.parse(back.records.firstWhere((SaveRecord r) => r.path == 'Data/GameData1.json')).money, 42);
    });
  });

  // A real save, kept out of the repository. Point FANTASIAN_SAMPLE_SAVE at a
  // root.json (any format) to run this.
  final String? sample = Platform.environment['FANTASIAN_SAMPLE_SAVE'];
  test('a real save: every slot parses, and an edit changes only its value', () {
    final LoadedSave save = SteamRootCodec().parse(File(sample!).readAsStringSync(), sourceDescription: sample);
    for (final SaveRecord record in save.records) {
      final SlotDocument doc = SlotDocument.parse(record);
      final String? firstEditable = doc.items
          .where((InventoryEntry e) => e.category.editable)
          .map((InventoryEntry e) => e.itemId)
          .firstOrNull;
      final SlotEdits edits = SlotEdits()
        ..money = doc.money + 1
        ..exp[doc.characters.first.characterId] = doc.characters.first.exp + 1;
      if (firstEditable != null) {
        edits.itemCounts[firstEditable] = doc.itemById(firstEditable)!.count + 1;
      }
      final SaveRecord out = doc.apply(edits);
      final Map<String, String> before = sections(record);
      final Map<String, String> after = sections(out);
      for (final String name in before.keys) {
        if (!<String>{'GameSystemInfo', 'PlayerStatus', 'Inventory'}.contains(name)) {
          expect(after[name], before[name], reason: '${record.fileLabel} $name');
        }
      }
      // Each edited section differs from the original by exactly its edits:
      // the same length, give or take the digits added.
      for (final String name in <String>['GameSystemInfo', 'PlayerStatus', 'Inventory']) {
        expect((after[name]!.length - before[name]!.length).abs(), lessThanOrEqualTo(3),
            reason: '${record.fileLabel} $name');
      }
      expect(jsonDecode(out.plaintext), isA<Map<String, Object?>>());
    }
  }, skip: sample == null ? 'FANTASIAN_SAMPLE_SAVE is not set' : null);
}
