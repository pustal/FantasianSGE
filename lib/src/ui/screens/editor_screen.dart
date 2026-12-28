/// The Edit tab: change gil, the party's EXP and skill points, and item
/// counts in a save, then save it or hand it to the Insert tab.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/constants.dart';
import '../../core/editor/item_catalog.dart';
import '../../core/editor/slot_document.dart';
import '../../core/save_locations.dart';
import '../../core/save_models.dart';
import '../controllers/editor_controller.dart';
import '../controllers/task_controller.dart';
import '../services/file_dialogs.dart';
import '../widgets/mac_access_notice.dart';
import '../widgets/number_field.dart';
import '../widgets/section_card.dart';
import '../widgets/slot_list.dart';
import 'page_frame.dart';

/// Counts above this get a caution: the largest stack seen in real saves is
/// in the hundreds, and the game's own cap is not documented.
const int _itemSoftLimit = 999;

/// Gil above this gets a caution, for the same reason.
const int _moneySoftLimit = 99999999;

/// The save editor.
class EditorScreen extends StatefulWidget {
  /// Creates the screen.
  const EditorScreen({
    required this.controller,
    this.onSendToInsert,
    this.dialogs = const FileDialogs(),
    super.key,
  });

  /// The tab's state, owned by the app shell.
  final EditorController controller;

  /// Hands an edited save to the Insert tab; `null` hides that action.
  final void Function(LoadedSave edited)? onSendToInsert;

  /// Native file dialogs (replaceable in tests).
  final FileDialogs dialogs;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  EditorController get _c => widget.controller;
  FileDialogs get _dialogs => widget.dialogs;

  Future<void> _pickFiles() async {
    final List<String>? paths = await _c.guardDialog<List<String>>(
      () => _dialogs.pickFiles(title: 'Pick a root.json, a FANTASIAN zip, or SaveDataEntity.sqlite (+ -wal, -shm)'),
    );
    if (paths != null && paths.isNotEmpty) {
      await _c.loadFiles(paths);
    }
  }

  Future<void> _pickFolder() async {
    final String? folder = await _c.guardDialog<String?>(
      () => _dialogs.pickFolder(title: 'Pick a FANTASIAN save folder'),
    );
    if (folder != null) {
      await _c.loadFolder(folder);
    }
  }

  Future<void> _saveAs() async {
    final Uint8List bytes;
    try {
      bytes = _c.buildRootJson();
    } on Object catch (error) {
      _c.showError(error);
      return;
    }
    final String? path = await _c.guardDialog<String?>(
      () => _dialogs.saveBytes(
        title: 'Save the edited save',
        fileName: SteamConstants.rootFileName,
        bytes: bytes,
        mimeType: 'application/json',
      ),
    );
    if (path != null) {
      _c.reportSaved(path);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (BuildContext context, Widget? _) => PageFrame(
      title: 'Save editor',
      intro:
          'Change gil, your party\'s EXP and skill points, and item counts in any '
          'save this app can open. Other slots and everything else in the save stay '
          'exactly as the game wrote them.',
      children: <Widget>[
        _openStep(context),
        if (_c.document case final SlotDocument doc) ...<Widget>[
          _slotStep(context, doc),
          _editStep(context, doc),
          _saveStep(context),
        ],
        if (_c.busy) const LinearProgressIndicator(),
        if (_c.error case final Object error) MessageBanner.fromError(error),
        if (_c.result case final ResultMessage result)
          MessageBanner(tone: result.tone, message: result.message, detail: result.detail),
      ],
    ),
  );

  Widget _openStep(BuildContext context) {
    final bool busy = _c.busy;
    final LoadedSave? source = _c.source;
    return SectionCard(
      step: 1,
      title: 'Open a save',
      description:
          'A Neo Dimension root.json, an Apple Arcade save folder (or a zip of it), '
          'or a root.json made by the old script.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_c.macAccess == MacSaveAccess.denied || _c.errorNeedsMacAccess) ...<Widget>[
            MacAccessNotice(
              onCheckAgain: () {
                _c.clearMessages();
                _c.discover();
              },
            ),
            const SizedBox(height: 16),
          ],
          ButtonRow(
            children: <Widget>[
              if (_c.macFolder != null)
                FilledButton.icon(
                  onPressed: busy ? null : _c.loadMacSave,
                  icon: const Icon(Icons.laptop_mac),
                  label: const Text('Use this Mac\'s save'),
                ),
              if (_c.steamRoots.isNotEmpty)
                FilledButton.icon(
                  onPressed: busy ? null : () => _c.loadSteamRoot(_c.steamRoots.first),
                  icon: const Icon(Icons.sports_esports_outlined),
                  label: const Text('Use this PC\'s save'),
                ),
              if (_dialogs.canPickFolders)
                OutlinedButton.icon(
                  onPressed: busy ? null : _pickFolder,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Choose folder…'),
                ),
              OutlinedButton.icon(
                onPressed: busy ? null : _pickFiles,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Choose files or zip…'),
              ),
            ],
          ),
          if (source != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              '${source.origin.label} · ${p.basename(source.sourceDescription)} · '
              '${source.records.length} slots',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ],
      ),
    );
  }

  Widget _slotStep(BuildContext context, SlotDocument doc) {
    final LoadedSave source = _c.source!;
    final List<SaveRecord> slots = source.records.toList()
      ..sort((SaveRecord a, SaveRecord b) => (a.slotNumber ?? 999).compareTo(b.slotNumber ?? 999));
    String label(SaveRecord record) {
      final SlotSummary s = record.summarise();
      final List<String> parts = <String>[
        record.gameLabel,
        if (s.playTime != null) formatPlayTime(s.playTime!),
        if (s.savedAt != null) s.savedAt!,
        if (_c.isEdited(record.path)) 'edited',
      ];
      return parts.join('  ·  ');
    }

    return SectionCard(
      step: 2,
      title: 'Pick a slot',
      description: 'Edits are kept per slot until you save, so you can change several.',
      child: DropdownButtonFormField<String>(
        initialValue: _c.slotPath,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Slot', border: OutlineInputBorder()),
        items: <DropdownMenuItem<String>>[
          for (final SaveRecord record in slots)
            DropdownMenuItem<String>(value: record.path, child: Text(label(record))),
        ],
        onChanged: (String? path) => path == null ? null : _c.selectSlot(path),
      ),
    );
  }

  Widget _editStep(BuildContext context, SlotDocument doc) {
    final ThemeData theme = Theme.of(context);
    final SlotEdits edits = _c.slotEdits;
    final String slot = _c.slotPath!;
    return SectionCard(
      step: 3,
      title: 'Edit ${doc.record.gameLabel}',
      description:
          'FANTASIAN\'s own limits are not documented. Values are capped at what the '
          'game can store, but keep amounts believable and check the slot in game '
          'before playing on.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Gil', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: NumberField(
              key: ValueKey<String>('$slot/money'),
              label: 'Gil',
              value: edits.money ?? doc.money,
              original: doc.money,
              softLimit: _moneySoftLimit,
              width: 220,
              onChanged: _c.setMoney,
            ),
          ),
          const SizedBox(height: 20),
          Text('Party', style: theme.textTheme.titleMedium),
          Text(
            'The game works out each level from EXP. Skill points are the unspent '
            'points for the skill board.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          for (final CharacterStats character in doc.characters)
            _CharacterRow(
              key: ValueKey<String>('$slot/${character.characterId}'),
              character: character,
              exp: edits.exp[character.characterId] ?? character.exp,
              growth: edits.growthPoints[character.characterId] ?? character.growthPoints,
              onExp: (int? v) => _c.setExp(character, v),
              onGrowth: (int? v) => _c.setGrowthPoints(character, v),
            ),
          const SizedBox(height: 20),
          Text('Items', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final ItemCategory category in ItemCategory.values)
                ChoiceChip(
                  label: Text(category.label),
                  selected: _c.category == category,
                  onSelected: (_) => _c.setCategory(category),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: ValueKey<String>('$slot/search'),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search this category by name or ID',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: _c.setQuery,
          ),
          const SizedBox(height: 8),
          _ItemList(controller: _c, slot: slot),
          const SizedBox(height: 12),
          _AddItem(controller: _c),
        ],
      ),
    );
  }

  Widget _saveStep(BuildContext context) {
    final bool busy = _c.busy;
    final int changes = _c.totalChanges;
    final bool any = changes > 0 && !busy;
    final void Function(LoadedSave)? send = widget.onSendToInsert;
    return SectionCard(
      step: 4,
      title: 'Save your changes',
      description: changes == 0
          ? 'Nothing changed yet.'
          : '$changes change${changes == 1 ? '' : 's'}. Saved files use the encrypted '
                'format Neo Dimension reads. Close the game before replacing its save.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ButtonRow(
            children: <Widget>[
              FilledButton.icon(
                onPressed: any ? _saveAs : null,
                icon: const Icon(Icons.save_alt),
                label: const Text('Save edited root.json…'),
              ),
              if (_c.canSaveOverOpened)
                OutlinedButton.icon(
                  onPressed: any ? _c.saveOverOpened : null,
                  icon: const Icon(Icons.save),
                  label: Text('Save over ${p.basename(_c.openedFile!)} (keeps a backup)'),
                ),
              if (send != null && _c.canSendToInsert)
                OutlinedButton.icon(
                  onPressed: any ? () => _c.sendToInsert(send) : null,
                  icon: const Icon(Icons.laptop_mac),
                  label: const Text('Put into Apple Arcade…'),
                ),
            ],
          ),
          if (_c.isEdited(_c.slotPath!)) ...<Widget>[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : _c.discardSlotEdits,
                icon: const Icon(Icons.undo),
                label: const Text('Discard changes to this slot'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One character: label, party marker, EXP and skill points.
class _CharacterRow extends StatelessWidget {
  const _CharacterRow({
    required this.character,
    required this.exp,
    required this.growth,
    required this.onExp,
    required this.onGrowth,
    super.key,
  });

  final CharacterStats character;
  final int exp;
  final int growth;
  final ValueChanged<int?> onExp;
  final ValueChanged<int?> onGrowth;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 150,
            child: Row(
              children: <Widget>[
                Flexible(child: Text(character.label, style: theme.textTheme.titleSmall)),
                if (character.inActiveParty) ...<Widget>[
                  const SizedBox(width: 6),
                  Tooltip(
                    message: 'In the active party',
                    child: Icon(Icons.star, size: 16, color: theme.colorScheme.primary),
                  ),
                ],
              ],
            ),
          ),
          NumberField(label: 'EXP', value: exp, original: character.exp, onChanged: onExp),
          NumberField(
            label: 'Skill points',
            value: growth,
            original: character.growthPoints,
            width: 130,
            onChanged: onGrowth,
          ),
        ],
      ),
    );
  }
}

/// The filtered inventory list with a count field per item.
class _ItemList extends StatelessWidget {
  const _ItemList({required this.controller, required this.slot});

  final EditorController controller;
  final String slot;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<InventoryEntry> items = controller.visibleItems();
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text('No items here.', style: theme.textTheme.bodyMedium),
      );
    }
    final SlotEdits edits = controller.slotEdits;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1),
            _ItemRow(
              key: ValueKey<String>('$slot/item/${items[i].itemId}'),
              entry: items[i],
              count: edits.addedItems[items[i].itemId]?.count ??
                  edits.itemCounts[items[i].itemId] ??
                  items[i].count,
              added: edits.addedItems.containsKey(items[i].itemId),
              controller: controller,
            ),
          ],
        ],
      ),
    );
  }
}

/// One inventory row. Story items show their count read-only.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.entry,
    required this.count,
    required this.added,
    required this.controller,
    super.key,
  });

  final InventoryEntry entry;
  final int count;
  final bool added;
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool editable = entry.category.editable;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(ItemCatalog.displayName(entry.itemId), style: theme.textTheme.titleSmall),
                Text(
                  added ? '${entry.itemId} · added' : entry.itemId,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (editable)
            NumberField(
              label: 'Count',
              value: count,
              original: added ? count : entry.count,
              softLimit: _itemSoftLimit,
              width: 130,
              onChanged: (int? v) => controller.setItemCount(entry, v),
            )
          else
            Tooltip(
              message: 'Story items stay as they are: changing them can break quests.',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.lock_outline, size: 16, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text('$count', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          if (added)
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close),
              onPressed: () => controller.removeAddedItem(entry.itemId),
            ),
        ],
      ),
    );
  }
}

/// "Add an item": items known from other slots of the same save.
class _AddItem extends StatelessWidget {
  const _AddItem({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final List<String> addable = controller.addableItems();
    if (addable.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: DropdownMenu<String>(
            key: ValueKey<String>('${controller.slotPath}/add/${addable.length}'),
            expandedInsets: EdgeInsets.zero,
            enableFilter: true,
            requestFocusOnTap: true,
            label: const Text('Add an item from another slot'),
            dropdownMenuEntries: <DropdownMenuEntry<String>>[
              for (final String id in addable)
                DropdownMenuEntry<String>(
                  value: id,
                  label: '${ItemCatalog.displayName(id)} ($id)',
                ),
            ],
            onSelected: (String? id) => id == null ? null : controller.addItem(id),
          ),
        ),
      ],
    );
  }
}
