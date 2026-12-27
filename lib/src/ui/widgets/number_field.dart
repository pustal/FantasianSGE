/// A whole-number text field for the save editor.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/editor/slot_document.dart' show maxSaveInt;
import 'slot_list.dart' show formatThousands;

/// An editable whole number that shows the original value once changed.
///
/// Reports `null` through [onChanged] when the field is emptied, which the
/// editor treats as "undo this edit". Digits only, and never more than the
/// game can hold ([maxSaveInt]).
class NumberField extends StatefulWidget {
  /// Creates a field showing [value], where [original] is the value as loaded.
  const NumberField({
    required this.label,
    required this.value,
    required this.original,
    required this.onChanged,
    this.width = 170,
    this.softLimit,
    super.key,
  });

  /// Field label.
  final String label;

  /// The current value (edited or original).
  final int value;

  /// The value as loaded from the save.
  final int original;

  /// Called with the new value, or `null` when the field is emptied.
  final ValueChanged<int?> onChanged;

  /// Field width.
  final double width;

  /// Above this the field shows a caution, for amounts the game is unlikely
  /// to have been designed for. Not enforced.
  final int? softLimit;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final TextEditingController _text = TextEditingController(text: '${widget.value}');

  @override
  void didUpdateWidget(NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow outside changes (e.g. "discard changes") without fighting the
    // player's typing: only rewrite the text when it means a different number.
    if (int.tryParse(_text.text) != widget.value && _text.text.isNotEmpty) {
      _text.text = '${widget.value}';
    } else if (_text.text.isEmpty && widget.value != widget.original) {
      _text.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool changed = widget.value != widget.original;
    final int? soft = widget.softLimit;
    final String? helper = soft != null && widget.value > soft
        ? 'Above ${formatThousands(soft)}: check it in game'
        : changed
        ? 'was ${formatThousands(widget.original)}'
        : null;
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _text,
        keyboardType: TextInputType.number,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
          _MaxValueFormatter(maxSaveInt),
        ],
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: helper,
          isDense: true,
          border: const OutlineInputBorder(),
          suffixIcon: changed
              ? IconButton(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo, size: 18),
                  onPressed: () {
                    _text.text = '${widget.original}';
                    widget.onChanged(null);
                  },
                )
              : null,
        ),
        onChanged: (String text) => widget.onChanged(int.tryParse(text)),
      ),
    );
  }
}

/// Rejects input that would exceed [max], so the field can never hold a
/// number the game would overflow on.
class _MaxValueFormatter extends TextInputFormatter {
  _MaxValueFormatter(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) {
      return newValue;
    }
    final int? parsed = int.tryParse(newValue.text);
    return parsed == null || parsed > max ? oldValue : newValue;
  }
}
