import 'dart:convert';
import 'dart:typed_data';

/// Hand-built, non-player KV3 v5 fixture. The private list comes before
/// LastUsedBuilds and the root uses three different array encodings.
Uint8List sampleBuildFile({bool compressed = false, bool empty = false}) {
  final nameLane = utf8.encode(
    'Favorites\x00Unpublished\x00SavedLastUsed\x00LastUsedBuilds\x00hero_mock\x00',
  );
  Uint8List integers(List<int> values) {
    final data = ByteData(values.length * 4);
    for (final (i, v) in values.indexed) {
      data.setUint32(4 * i, v, Endian.little);
    }
    return data.buffer.asUint8List();
  }

  final rows = empty
      ? <List<int>>[]
      : [
          [1, 2, 3, 4, 5, 6],
          [1, 2, 3, 4, 5, 6],
        ];
  final words = [0, 1, 0, 2, rows.length ~/ 2, 3, 4, 2];
  final types = [9, 24, 7, 8, 10, 7, 9, 11];
  final first = Uint8List.fromList([
    ...nameLane,
    for (var i = nameLane.length; i % 4 != 0; i++) 0,
    ...integers([5]),
  ]);
  final second = Uint8List.fromList([
    ...integers([4, 1]),
    rows.length ~/ 2,
    0,
    0,
    0,
    ...integers(words),
    ...types,
    ...integers([for (final row in rows) row.length, 0xffeedd00]),
    if (compressed)
      for (final row in rows) ...[row.length + 1, 0],
  ]);
  List<int> pack(List<int> bytes) {
    if (!compressed) return bytes;
    return [
      if (bytes.length < 15)
        bytes.length << 4
      else ...[
        0xf0,
        bytes.length - 15,
      ],
      ...bytes,
    ];
  }

  final body1 = pack(first), body2 = pack(second);
  return Uint8List.fromList([
    5,
    0x33,
    0x56,
    0x4b,
    0x7c,
    0x16,
    0x12,
    0x74,
    0xe9,
    6,
    0x98,
    0x46,
    0xaf,
    0xf2,
    0xe6,
    0x3e,
    0xb5,
    0x90,
    0x37,
    0xe7,
    ...integers([
      compressed ? 1 : 0,
      compressed ? 0x40000000 : 0,
      nameLane.length,
      1,
      0,
      types.length,
      0x30002,
      first.length + second.length,
      body1.length + body2.length,
      rows.length,
      rows.length * 6,
      0,
      compressed ? rows.length * 2 : 0,
      first.length,
      compressed ? body1.length : 0,
      second.length,
      compressed ? body2.length : 0,
      1,
      0,
      words.length,
      0,
      6,
      2,
      3,
      3,
    ]),
    ...body1,
    ...body2,
    for (final row in rows) ...pack(row),
    if (rows.isNotEmpty) ...integers([0xffeedd00]),
  ]);
}
