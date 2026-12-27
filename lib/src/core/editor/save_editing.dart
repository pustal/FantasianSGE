/// Applies the Edit tab's changes to a whole save and builds what comes out
/// of it.
library;

import '../save_exception.dart';
import '../save_models.dart';
import '../steam_root.dart';
import 'json_patch.dart' show JsonPatch;
import 'slot_document.dart';

/// Edits across the slots of one loaded save.
final class SaveEditing {
  /// Creates the service, using [steamCodec] to build Neo Dimension files.
  SaveEditing({SteamRootCodec? steamCodec}) : _steam = steamCodec ?? SteamRootCodec();

  final SteamRootCodec _steam;

  /// Returns [source] with each slot in [edits] (keyed by slot path) changed.
  ///
  /// Slots without edits are carried over untouched. The result has origin
  /// [SaveOrigin.edited] and keeps [source]'s metadata, so it can still be
  /// merged into a Neo Dimension file or inserted into Apple Arcade. See
  /// [SlotDocument.apply] for how each slot is changed and checked; nothing
  /// is changed by [JsonPatch] beyond the edited values.
  LoadedSave apply(LoadedSave source, Map<String, SlotEdits> edits) {
    final Iterable<String> unknown = edits.keys.where(
      (String path) => !source.records.any((SaveRecord record) => record.path == path),
    );
    if (unknown.isNotEmpty) {
      throw SaveException('${unknown.first} is not in this save.');
    }
    return LoadedSave(
      origin: SaveOrigin.edited,
      sourceDescription: source.sourceDescription,
      records: <SaveRecord>[
        for (final SaveRecord record in source.records)
          switch (edits[record.path]) {
            final SlotEdits slotEdits when !slotEdits.isEmpty =>
              SlotDocument.parse(record).apply(slotEdits),
            _ => record,
          },
      ],
      arcadeMetadata: source.arcadeMetadata,
      steamRoot: source.steamRoot,
    );
  }

  /// Builds a Neo Dimension `root.json` holding every slot of [edited].
  ///
  /// When the original was a Neo Dimension file ([originalOrigin]), its
  /// top-level fields are kept, so the result is that same file with the
  /// edits in it. Anything else (an Apple Arcade save, a FantasianSGE 0.1
  /// file) becomes a fresh Neo Dimension file in the encrypted format the
  /// current game reads.
  SteamBuildResult buildSteamRoot(LoadedSave edited, {required SaveOrigin originalOrigin}) {
    final bool fromSteam = originalOrigin == SaveOrigin.neoDimension && edited.steamRoot != null;
    return _steam.build(
      edited.records,
      template: fromSteam
          ? LoadedSave(
              origin: SaveOrigin.neoDimension,
              sourceDescription: edited.sourceDescription,
              records: edited.records,
              steamRoot: edited.steamRoot,
            )
          : null,
      arcadeMetadata: edited.arcadeMetadata,
    );
  }
}
