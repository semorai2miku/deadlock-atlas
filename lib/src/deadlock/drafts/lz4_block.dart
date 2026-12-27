import 'dart:typed_data';

/// Decodes one raw LZ4 block. KV3 uses independent metadata blocks but its
/// external blobs share a continuous history across frame boundaries.
void decodeLz4Block(
  Uint8List source,
  Uint8List target,
  int offset,
  int length,
) {
  final end = offset + length;
  if (offset < 0 || length < 0 || end > target.length) {
    throw const FormatException('Invalid LZ4 destination');
  }
  var read = 0;
  var write = offset;

  int size(int count) {
    if (count != 15) return count;
    while (read < source.length) {
      final extra = source[read++];
      count += extra;
      if (extra != 255) return count;
    }
    throw const FormatException('Incomplete LZ4 length');
  }

  while (read < source.length) {
    final token = source[read++];
    final literal = size(token >> 4);
    if (literal > source.length - read || literal > end - write) {
      throw const FormatException('Invalid LZ4 literal');
    }
    target.setRange(write, write + literal, source, read);
    read += literal;
    write += literal;
    if (read == source.length) break;
    if (read + 2 > source.length) {
      throw const FormatException('Incomplete LZ4 distance');
    }
    final distance = source[read] | source[read + 1] << 8;
    read += 2;
    final run = 4 + size(token & 15);
    if (distance == 0 || distance > write || run > end - write) {
      throw const FormatException('Invalid LZ4 reference');
    }
    // A match can be longer than the source distance.
    for (var i = 0; i < run; i++) {
      target[write] = target[write - distance];
      write++;
    }
  }
  if (write != end) throw const FormatException('Short LZ4 block');
}
