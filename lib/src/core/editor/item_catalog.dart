/// Readable names and categories for the game's internal item IDs.
///
/// The save only stores IDs such as `Item_Recover_PotionS` or
/// `WpSword_OW_Nm01`; the game's display names live in its own data files,
/// which this app does not have. These helpers derive a category from the
/// ID's prefix and a tidier name from the rest, and the UI always shows the
/// raw ID beside it so nothing is guessed silently.
library;

/// The kinds of inventory entry, in the order the editor lists them.
enum ItemCategory {
  /// Potions, ethers and other restoring items (`Item_Recover_*`).
  recovery('Recovery'),

  /// Items used in battle (`Item_Battle_*`).
  battle('Battle'),

  /// Weapons (`Wp*`).
  weapon('Weapons'),

  /// Armour (`Armor*`).
  armor('Armor'),

  /// Accessories (`Acce_*`).
  accessory('Accessories'),

  /// Crafting materials and collectibles (`Item_Material_*`, `Item_Collect_*`).
  material('Materials'),

  /// Story items: key items, quest items, gates and box keys. Read-only in
  /// the editor, because changing them can break quest and story progress.
  key('Key items'),

  /// Anything not recognised.
  other('Other');

  const ItemCategory(this.label);

  /// Name shown in the category filter.
  final String label;

  /// Whether the editor lets the player change counts in this category.
  bool get editable => this != ItemCategory.key;
}

/// Category and name lookups for item IDs.
abstract final class ItemCatalog {
  /// Story-item prefixes; see [ItemCategory.key].
  static const List<String> _keyPrefixes = <String>[
    'Item_Key_',
    'Item_Quest_',
    'Item_Gate_',
    'Item_BoxKey_',
  ];

  /// The category of [itemId], from its prefix.
  static ItemCategory categoryOf(String itemId) {
    if (_keyPrefixes.any(itemId.startsWith)) {
      return ItemCategory.key;
    }
    if (itemId.startsWith('Item_Recover_')) {
      return ItemCategory.recovery;
    }
    if (itemId.startsWith('Item_Battle_')) {
      return ItemCategory.battle;
    }
    if (itemId.startsWith('Item_Material_') || itemId.startsWith('Item_Collect_')) {
      return ItemCategory.material;
    }
    if (itemId.startsWith('Wp')) {
      return ItemCategory.weapon;
    }
    if (itemId.startsWith('Armor')) {
      return ItemCategory.armor;
    }
    if (itemId.startsWith('Acce_')) {
      return ItemCategory.accessory;
    }
    return ItemCategory.other;
  }

  /// A tidier name for [itemId]: the category prefix dropped, words split at
  /// capitals and underscores. `Item_Recover_PotionS` becomes `Potion S`,
  /// `Acce_ResistCurse` becomes `Resist Curse`, `WpSword_OW_Nm01` becomes
  /// `Sword OW Nm01`.
  static String displayName(String itemId) {
    String rest = itemId;
    for (final String prefix in <String>[
      ..._keyPrefixes,
      'Item_Recover_',
      'Item_Battle_',
      'Item_Material_',
      'Item_Collect_',
      'Item_',
      'Acce_',
      'Wp',
    ]) {
      if (rest.startsWith(prefix)) {
        rest = rest.substring(prefix.length);
        break;
      }
    }
    final String spaced = rest
        .replaceAll('_', ' ')
        // "PotionS" -> "Potion S", "ResistCurse" -> "Resist Curse".
        .replaceAllMapped(RegExp('([a-z])([A-Z0-9])'), (Match m) => '${m[1]} ${m[2]}');
    return spaced.trim().isEmpty ? itemId : spaced.trim();
  }

  /// The weapon kind of a weapon ID, e.g. `Sword` for `WpSword_OW_Nm01`, or
  /// `null` for anything that is not a weapon. Used to tell the party apart,
  /// since the save names characters only by ID (`PC001`).
  static String? weaponKind(String itemId) =>
      RegExp(r'^Wp([A-Za-z]+)_').firstMatch(itemId)?.group(1);
}
