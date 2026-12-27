import 'dart:convert';
import 'dart:typed_data';

import 'package:luma/src/deadlock/drafts/lz4_block.dart';

const _signature = [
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
];
const _trailer = 0xffeedd00;
const _headerSize = 120;
const _frameSize = 16384;
const maxCacheBytes = 8 * 1024 * 1024;

void requireFormat(bool valid, String reason) {
  if (!valid) throw FormatException(reason);
}

int _aligned(int offset) => (offset + 3) & ~3;

final class _Reader {
  _Reader(this.bytes) : data = ByteData.sublistView(bytes);
  final Uint8List bytes;
  final ByteData data;
  int offset = 0;
  int get left => bytes.length - offset;

  Uint8List take(int count) {
    requireFormat(count >= 0 && count <= left, 'Truncated build cache');
    final start = offset;
    offset += count;
    return Uint8List.sublistView(bytes, start, offset);
  }

  int word() {
    requireFormat(left >= 4, 'Truncated KV3 word');
    offset += 4;
    return data.getUint32(offset - 4, Endian.little);
  }

  List<int> words(int count) {
    requireFormat(count <= left ~/ 4, 'Invalid KV3 word count');
    return List.generate(count, (_) => word());
  }

  Uint8List block(int size, int encoded) {
    if (encoded == 0) return take(size);
    final output = Uint8List(size);
    decodeLz4Block(take(encoded), output, 0, size);
    return output;
  }
}

Uint8List _words(Iterable<int> words) {
  final buffer = ByteData(words.length * 4);
  var offset = 0;
  for (final word in words) {
    buffer.setUint32(offset, word, Endian.little);
    offset += 4;
  }
  return buffer.buffer.asUint8List();
}

/// Narrow KV3 v5 profile for Deadlock's cached_hero_builds file. No generic
/// deserialization or fallback writes for unknown layouts. All offsets are
/// checked before allocating buffers. The first metadata block stays intact.
final class KvBuildContainer {
  KvBuildContainer._(
    this._header,
    this._dictionary,
    this.strings,
    this.objectLengths,
    this.bytes,
    this.words,
    this.types,
    this.blobs,
  );

  final Uint8List _header;
  final Uint8List _dictionary;
  final List<String> strings;
  final List<int> objectLengths;
  final List<int> bytes;
  final List<int> words;
  final List<int> types;
  final List<Uint8List> blobs;

  factory KvBuildContainer.read(Uint8List file) {
    requireFormat(file.length <= maxCacheBytes, 'Build cache too large');
    final input = _Reader(file);
    final header = input.take(_headerSize);
    for (var i = 0; i < _signature.length; i++) {
      requireFormat(header[i] == _signature[i], 'Unsupported KV3 signature');
    }
    int field(int offset) => input.data.getUint32(offset, Endian.little);
    final compressed = field(20) == 1;
    requireFormat(
      (compressed && field(24) == _frameSize << 16) ||
          (field(20) == 0 && field(24) == 0),
      'Unsupported KV3 compression',
    );
    requireFormat(
      field(32) == 1 &&
          field(36) == 0 &&
          field(64) == 0 &&
          field(92) == 0 &&
          field(100) == 0,
      'Unexpected numeric lanes',
    );
    final firstSize = field(72), secondSize = field(80);
    final firstStored = field(76), secondStored = field(84);
    final total = field(48), count = field(56), blobSize = field(60);
    requireFormat(
      firstSize == _aligned(field(28)) + 4 &&
          firstSize <= 128 * 1024 &&
          secondSize <= 512 * 1024 &&
          total == firstSize + secondSize &&
          total + blobSize <= maxCacheBytes &&
          count <= 4096 &&
          field(108) == 2,
      'Invalid KV3 block sizes',
    );
    requireFormat(
      compressed
          ? firstStored > 0 &&
                secondStored > 0 &&
                field(52) == firstStored + secondStored
          : firstStored == 0 &&
                secondStored == 0 &&
                field(68) == 0 &&
                (field(52) == total || field(52) == 0),
      'Invalid KV3 compressed sizes',
    );

    final first = input.block(firstSize, firstStored);
    final dict = _Reader(first);
    final encoded = dict.take(field(28));
    dict.take(_aligned(dict.offset) - dict.offset);
    final strings = utf8.decode(encoded).split('\u0000');
    requireFormat(
      strings.removeLast().isEmpty &&
          strings.length == dict.word() &&
          strings.length <= 4096 &&
          dict.left == 0,
      'Invalid KV3 dictionary',
    );

    final second = _Reader(input.block(secondSize, secondStored));
    final objectLengths = second.words(field(108));
    final bytes = second.take(field(88)).toList();
    second.take(_aligned(second.offset) - second.offset);
    final words = second.words(field(96));
    final types = second.take(field(40)).toList();
    final sizes = second.words(count);
    requireFormat(
      second.word() == _trailer &&
          second.left == field(68) &&
          sizes.fold<int>(0, (sum, n) => sum + n) == blobSize,
      'Invalid KV3 blob table',
    );
    final body = compressed ? Uint8List(blobSize) : input.take(blobSize);
    final blobs = <Uint8List>[];
    var start = 0;
    for (final size in sizes) {
      requireFormat(
        size > 0 && size <= 256 * 1024,
        'Invalid build record size',
      );
      final end = start + size;
      if (compressed) {
        for (var at = start; at < end; at += _frameSize) {
          requireFormat(second.left >= 2, 'Missing LZ4 frame');
          final length = second.data.getUint16(second.offset, Endian.little);
          second.offset += 2;
          decodeLz4Block(
            input.take(length),
            body,
            at,
            (end - at).clamp(0, _frameSize),
          );
        }
      }
      blobs.add(Uint8List.sublistView(body, start, end));
      start = end;
    }
    if (count > 0) requireFormat(input.word() == _trailer, 'Wrong KV3 trailer');
    requireFormat(
      second.left == 0 && input.left == 0,
      'Unexpected trailing data',
    );
    return KvBuildContainer._(
      header,
      first,
      strings,
      objectLengths,
      bytes,
      words,
      types,
      blobs,
    );
  }

  /// Write the same KV3 format with raw, uncompressed buffers. This avoids
  /// recompressing unrelated player builds or changing their protobuf bytes.
  Uint8List encode({required int elementHint}) {
    final header = Uint8List.fromList(_header);
    final data = ByteData.sublistView(header);
    final second = BytesBuilder(copy: false)
      ..add(_words(objectLengths))
      ..add(bytes)
      ..add(Uint8List(_aligned(bytes.length) - bytes.length))
      ..add(_words(words))
      ..add(types)
      ..add(_words(blobs.map((b) => b.length)))
      ..add(_words([_trailer]));
    final size = _dictionary.length + second.length;
    final totalBlobs = blobs.fold<int>(
      0,
      (length, blob) => length + blob.length,
    );
    requireFormat(
      _headerSize + size + totalBlobs + 4 <= maxCacheBytes,
      'Build cache full',
    );
    void set(int offset, int value) =>
        data.setUint32(offset, value, Endian.little);
    for (final offset in [20, 24, 68, 76, 84]) {
      set(offset, 0);
    }
    set(40, types.length);
    set(48, size);
    set(52, size);
    set(56, blobs.length);
    set(60, totalBlobs);
    set(80, second.length);
    set(88, bytes.length);
    set(96, words.length);
    set(116, elementHint);
    final result = BytesBuilder(copy: false)
      ..add(header)
      ..add(_dictionary)
      ..add(second.takeBytes());
    for (final blob in blobs) {
      result.add(blob);
    }
    if (blobs.isNotEmpty) result.add(_words([_trailer]));
    return result.takeBytes();
  }
}
