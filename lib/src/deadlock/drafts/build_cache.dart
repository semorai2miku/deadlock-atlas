import 'dart:typed_data';

import 'package:luma/src/deadlock/drafts/kv_container.dart';

const _blob = 7;
const _array = 8;
const _object = 9;
const _typed = 10;
const _shortArray = 24;
const _private = 'Unpublished';
const _lastUsed = 'LastUsedBuilds';
const _lists = {'Favorites', _private, 'SavedLastUsed'};

typedef _ArraySlot = ({
  int typeAt,
  int wordAt,
  int byteAt,
  int firstBlob,
  int length,
});

/// The game can choose a different root key order and can store empty arrays
/// without a blob type. Locate the private array by name, never by position.
final class BuildCache {
  BuildCache._(this._file, this._arrays, this._lastIds);
  final KvBuildContainer _file;
  final Map<String, _ArraySlot> _arrays;
  final Map<String, int> _lastIds;

  factory BuildCache.read(Uint8List source) {
    final file = KvBuildContainer.read(source);
    var typeAt = 0, byteAt = 0, wordAt = 0, blobAt = 0;
    int consume(List<int> lane, int position) {
      requireFormat(position < lane.length, 'Truncated KV3 lane');
      return lane[position];
    }

    int type() => consume(file.types, typeAt++);
    int word() => consume(file.words, wordAt++);
    String key() {
      final index = word();
      requireFormat(index < file.strings.length, 'Unknown key');
      return file.strings[index];
    }

    int id() => switch (type()) {
      11 || 12 => word(),
      15 || 26 => 0,
      16 || 27 => 1,
      _ => throw const FormatException('Unknown last-used build type'),
    };
    final arrays = <String, _ArraySlot>{};
    final lastIds = <String, int>{};
    final known = <String>{};
    requireFormat(
      type() == _object && file.objectLengths.first == 4,
      'Unexpected build cache root',
    );
    for (var n = 0; n < 4; n++) {
      final name = key();
      requireFormat(known.add(name), 'Duplicate build group');
      if (name == _lastUsed) {
        requireFormat(
          type() == _object && file.objectLengths[1] <= 4096,
          'Unknown last-used group',
        );
        for (var i = 0; i < file.objectLengths[1]; i++) {
          final hero = key();
          requireFormat(
            hero.startsWith('hero_') && !lastIds.containsKey(hero),
            'Invalid hero key',
          );
          lastIds[hero] = id();
        }
        continue;
      }
      requireFormat(_lists.contains(name), 'Unsupported build group');
      final position = typeAt, countWord = wordAt, countByte = byteAt;
      final kind = type();
      requireFormat(
        kind == _array || kind == _shortArray || kind == _typed,
        'Unexpected array type',
      );
      final length = kind == _shortArray
          ? consume(file.bytes, byteAt++)
          : word();
      requireFormat(
        blobAt + length <= file.blobs.length,
        'Build count mismatch',
      );
      // A regular array carries a type per entry, a typed one only once.
      for (var i = 0; i < (kind == _array ? length : 1); i++) {
        requireFormat(type() == _blob, 'Unexpected build element');
      }
      arrays[name] = (
        typeAt: position,
        wordAt: countWord,
        byteAt: countByte,
        firstBlob: blobAt,
        length: length,
      );
      blobAt += length;
    }
    requireFormat(
      known.contains(_lastUsed) &&
          arrays.length == 3 &&
          byteAt == file.bytes.length &&
          wordAt == file.words.length &&
          typeAt == file.types.length &&
          blobAt == file.blobs.length,
      'Inconsistent build cache',
    );
    return BuildCache._(file, arrays, lastIds);
  }

  int get privateCount => _arrays[_private]!.length;
  Iterable<int> get lastIds => _lastIds.values;
  Iterable<Uint8List> get drafts => _records(_private);
  Iterable<Uint8List> _records(String key) {
    final list = _arrays[key]!;
    return _file.blobs.getRange(list.firstBlob, list.firstBlob + list.length);
  }

  /// Keep the original container immutable so verification compares every
  /// record against the input, including favorites and last-used builds.
  static Uint8List append(Uint8List source, Uint8List record) {
    final work = BuildCache.read(source);
    final slot = work._arrays[_private]!;
    final data = work._file;
    final count = slot.length + 1;
    requireFormat(
      count <= 255 && record.isNotEmpty,
      'Invalid private build append',
    );
    switch (data.types[slot.typeAt]) {
      case _shortArray:
        data.bytes[slot.byteAt] = count;
      case _typed:
        data.words[slot.wordAt] = count;
      case _array:
        if (slot.length == 0) {
          data.words.removeAt(slot.wordAt);
          data.types[slot.typeAt] = _shortArray;
          data.types.insert(slot.typeAt + 1, _blob);
          data.bytes.insert(slot.byteAt, count);
        } else {
          data.types.insert(slot.typeAt + 1 + slot.length, _blob);
          data.words[slot.wordAt] = count;
        }
    }
    data.blobs.insert(slot.firstBlob + slot.length, record);
    final hint = work._arrays.entries.fold<int>(0, (sum, group) {
      final n = group.key == _private ? count : group.value.length;
      return sum + (n == 0 ? 1 : n);
    });
    final output = data.encode(elementHint: hint);
    BuildCache.read(source)._verify(BuildCache.read(output), record);
    return output;
  }

  void _verify(BuildCache next, Uint8List added) {
    requireFormat(
      _lastIds.length == next._lastIds.length &&
          _lastIds.entries.every((e) => next._lastIds[e.key] == e.value),
      'Last used builds changed',
    );
    for (final key in _lists) {
      final expected = [..._records(key), if (key == _private) added];
      final actual = next._records(key).toList();
      requireFormat(expected.length == actual.length, 'Wrong build count');
      for (var i = 0; i < expected.length; i++) {
        final left = expected[i], right = actual[i];
        requireFormat(left.length == right.length, 'Build record truncated');
        for (var j = 0; j < left.length; j++) {
          requireFormat(left[j] == right[j], 'Existing build changed');
        }
      }
    }
  }
}
