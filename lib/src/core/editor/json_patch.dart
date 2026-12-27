/// Byte-preserving edits to JSON text.
///
/// The game writes its save sections with C#'s number formatting, which is
/// not what `jsonEncode` produces (`4.9751200675964359` comes back as
/// `4.9751200675964355`). Decoding a section and encoding it again would
/// therefore rewrite every float in it, even ones nobody touched. Instead the
/// editor finds the exact characters of the one value it changes and replaces
/// only those, so everything else stays byte for byte as the game wrote it.
library;

import 'dart:convert';

import '../save_exception.dart';

/// One step of a path into a JSON document: an object key ([String]) or an
/// array index ([int]).
typedef JsonPathSegment = Object;

/// The position of a value in a JSON text, as `[start, end)` offsets.
final class JsonSpan {
  /// Creates a span from [start] (inclusive) to [end] (exclusive).
  const JsonSpan(this.start, this.end);

  /// Offset of the value's first character.
  final int start;

  /// Offset just after the value's last character.
  final int end;
}

/// Finds and replaces values in JSON text without reformatting anything else.
abstract final class JsonPatch {
  /// Returns where the value at [path] sits in [source].
  ///
  /// Each segment is an object key (a [String]) or an array index (an [int]).
  /// Throws [SaveException] when the path does not exist or [source] is not
  /// valid JSON.
  static JsonSpan locate(String source, List<JsonPathSegment> path) {
    final _Scanner scanner = _Scanner(source);
    scanner.skipWhitespace();
    final JsonSpan span = scanner.find(path, 0);
    return span;
  }

  /// Returns [source] with the value at [path] replaced by [valueJson], which
  /// must itself be valid JSON (for a string, include its quotes; see
  /// [jsonEncode]).
  static String replace(String source, List<JsonPathSegment> path, String valueJson) {
    final JsonSpan span = locate(source, path);
    return source.replaceRange(span.start, span.end, valueJson);
  }

  /// Returns [source] with [elementJson] added as the last element of the
  /// array at [path]. Written in compact form (`,` with no space), which is
  /// how the game writes the sections this is used on.
  static String appendToArray(
    String source,
    List<JsonPathSegment> path,
    String elementJson,
  ) {
    final JsonSpan span = locate(source, path);
    if (source.codeUnitAt(span.start) != _openBracket) {
      throw SaveException('Expected a list at ${_describe(path)}.');
    }
    // The closing bracket is the span's last character.
    final int close = span.end - 1;
    final bool empty = source.substring(span.start + 1, close).trim().isEmpty;
    return source.replaceRange(close, close, empty ? elementJson : ',$elementJson');
  }

  /// A readable form of [path] for error messages, e.g. `itemTable.valueList[3]`.
  static String _describe(List<JsonPathSegment> path) {
    final StringBuffer out = StringBuffer();
    for (final JsonPathSegment segment in path) {
      if (segment is int) {
        out.write('[$segment]');
      } else {
        if (out.isNotEmpty) {
          out.write('.');
        }
        out.write(segment);
      }
    }
    return out.isEmpty ? '(root)' : out.toString();
  }
}

const int _openBrace = 0x7B; // {
const int _closeBrace = 0x7D; // }
const int _openBracket = 0x5B; // [
const int _closeBracket = 0x5D; // ]
const int _quote = 0x22; // "
const int _backslash = 0x5C; // \
const int _comma = 0x2C; // ,
const int _colon = 0x3A; // :

/// A minimal JSON reader that skips over values and records where they are,
/// without building any objects.
final class _Scanner {
  _Scanner(this._text);

  final String _text;
  int _pos = 0;

  /// Descends into the value at the current position following
  /// `path[depth..]`, and returns the span of the value it leads to.
  JsonSpan find(List<JsonPathSegment> path, int depth) {
    if (depth == path.length) {
      final int start = _pos;
      _skipValue();
      return JsonSpan(start, _pos);
    }
    final JsonPathSegment segment = path[depth];
    if (segment is String) {
      _expect(_openBrace, path, depth);
      skipWhitespace();
      if (_peek() == _closeBrace) {
        throw _missing(path, depth);
      }
      while (true) {
        skipWhitespace();
        final String key = _readKey();
        skipWhitespace();
        _expectChar(_colon);
        skipWhitespace();
        if (key == segment) {
          return find(path, depth + 1);
        }
        _skipValue();
        skipWhitespace();
        if (_peek() == _comma) {
          _pos++;
          continue;
        }
        throw _missing(path, depth);
      }
    }
    if (segment is int) {
      _expect(_openBracket, path, depth);
      skipWhitespace();
      int index = 0;
      if (_peek() == _closeBracket) {
        throw _missing(path, depth);
      }
      while (true) {
        skipWhitespace();
        if (index == segment) {
          return find(path, depth + 1);
        }
        _skipValue();
        index++;
        skipWhitespace();
        if (_peek() == _comma) {
          _pos++;
          continue;
        }
        throw _missing(path, depth);
      }
    }
    throw ArgumentError.value(segment, 'path', 'segments must be String or int');
  }

  /// Advances past spaces, tabs and line breaks.
  void skipWhitespace() {
    while (_pos < _text.length) {
      final int c = _text.codeUnitAt(_pos);
      if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) {
        return;
      }
      _pos++;
    }
  }

  /// Skips one complete value of any kind.
  void _skipValue() {
    skipWhitespace();
    final int c = _peek();
    if (c == _quote) {
      _skipString();
    } else if (c == _openBrace || c == _openBracket) {
      _skipContainer();
    } else {
      // A number, true, false or null: runs until a delimiter.
      final int start = _pos;
      while (_pos < _text.length) {
        final int d = _text.codeUnitAt(_pos);
        if (d == _comma || d == _closeBrace || d == _closeBracket || d <= 0x20) {
          break;
        }
        _pos++;
      }
      if (_pos == start) {
        throw const SaveException('A save section is not valid JSON (empty value).');
      }
    }
  }

  /// Skips an object or array, honouring strings that contain brackets.
  void _skipContainer() {
    int depth = 0;
    while (_pos < _text.length) {
      final int c = _text.codeUnitAt(_pos);
      if (c == _quote) {
        _skipString();
        continue;
      }
      if (c == _openBrace || c == _openBracket) {
        depth++;
      } else if (c == _closeBrace || c == _closeBracket) {
        depth--;
        if (depth == 0) {
          _pos++;
          return;
        }
      }
      _pos++;
    }
    throw const SaveException('A save section is not valid JSON (unclosed bracket).');
  }

  /// Skips a string literal including both quotes.
  void _skipString() {
    _pos++; // opening quote
    while (_pos < _text.length) {
      final int c = _text.codeUnitAt(_pos);
      if (c == _backslash) {
        _pos += 2;
        continue;
      }
      _pos++;
      if (c == _quote) {
        return;
      }
    }
    throw const SaveException('A save section is not valid JSON (unclosed string).');
  }

  /// Reads an object key, decoding any escapes so it compares correctly.
  String _readKey() {
    if (_peek() != _quote) {
      throw const SaveException('A save section is not valid JSON (expected a key).');
    }
    final int start = _pos;
    _skipString();
    final Object? key = jsonDecode(_text.substring(start, _pos));
    if (key is! String) {
      throw const SaveException('A save section is not valid JSON (bad key).');
    }
    return key;
  }

  int _peek() => _pos < _text.length ? _text.codeUnitAt(_pos) : -1;

  void _expect(int char, List<JsonPathSegment> path, int depth) {
    skipWhitespace();
    if (_peek() != char) {
      throw SaveException(
        'Expected ${char == _openBrace ? 'an object' : 'a list'} at '
        '${JsonPatch._describe(path.sublist(0, depth))}.',
      );
    }
    _pos++;
  }

  void _expectChar(int char) {
    if (_peek() != char) {
      throw const SaveException('A save section is not valid JSON.');
    }
    _pos++;
  }

  SaveException _missing(List<JsonPathSegment> path, int depth) =>
      SaveException('${JsonPatch._describe(path.sublist(0, depth + 1))} is not in this save.');
}
