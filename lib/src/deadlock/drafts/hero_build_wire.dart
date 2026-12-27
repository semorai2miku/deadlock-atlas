import 'dart:convert';
import 'dart:typed_data';

import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/l10n/language.dart';

/// CMsgHeroBuild and its local cache envelope. Only the fields necessary to
/// create an unpublished build are written. Existing envelopes stay opaque.
final class _Writer {
  final _out = BytesBuilder(copy: false);

  void _varint(int value) {
    // Protobuf int32 negative deltas are sign-extended, not zig-zag encoded.
    while ((value & ~127) != 0) {
      _out.addByte((value & 127) | 128);
      value = value >>> 7;
    }
    _out.addByte(value);
  }

  void integer(int field, int value) {
    _varint(field << 3);
    _varint(value);
  }

  void decimal(int field, double value) {
    _varint((field << 3) | 5);
    final buffer = ByteData(4)..setFloat32(0, value, Endian.little);
    _out.add(buffer.buffer.asUint8List());
  }

  void _bytes(int field, Uint8List bytes) {
    _varint((field << 3) | 2);
    _varint(bytes.length);
    _out.add(bytes);
  }

  void text(int field, String value) => _bytes(field, utf8.encode(value));
  void message(int field, _Writer message) => _bytes(field, message.finish());
  Uint8List finish() => _out.takeBytes();
}

typedef DraftIdentity = ({int id, int hero, int account, String name});

/// Read just the identity of old drafts. Bounds and wire types are checked
/// even for unrecognized fields. No old message is ever re-serialized.
final class _Fields {
  _Fields(Uint8List bytes) {
    var index = 0;
    int varint() {
      var value = 0;
      for (var shift = 0; shift < 64 && index < bytes.length; shift += 7) {
        final b = bytes[index++];
        if (shift == 63 && b > 1) break;
        value |= (b & 127) << shift;
        if (b < 128) return value;
      }
      throw const FormatException('Malformed protobuf integer');
    }

    Uint8List take(int length) {
      if (length < 0 || length > bytes.length - index) {
        throw const FormatException('Truncated protobuf field');
      }
      final start = index;
      index += length;
      return Uint8List.sublistView(bytes, start, index);
    }

    while (index < bytes.length) {
      final tag = varint();
      if (tag < 8 || tag > 0xffffffff) {
        throw const FormatException('Invalid protobuf tag');
      }
      final id = tag >> 3;
      final value = switch (tag & 7) {
        0 => varint(),
        1 => take(8),
        2 => take(varint()),
        5 => take(4),
        _ => throw const FormatException('Unsupported protobuf type'),
      };
      if (id <= 5) _fields[id] = value;
    }
  }
  final _fields = <int, Object>{};
  int number(int field) {
    final value = _fields[field];
    if (value is! int || value < 0 || value > 0xffffffff) {
      throw const FormatException('Missing build identifier');
    }
    return value;
  }

  Uint8List bytes(int field) {
    final value = _fields[field];
    if (value is! Uint8List) throw const FormatException('Missing build body');
    return value;
  }
}

DraftIdentity draftIdentity(Uint8List record) {
  final body = _Fields(_Fields(record).bytes(1));
  return (
    id: body.number(1),
    hero: body.number(2),
    account: body.number(3),
    name: utf8.decode(body.bytes(5)),
  );
}

Uint8List encodeDraft(
  PrivateBuild build, {
  required int id,
  required int account,
  required int timestamp,
}) {
  if (!PlayerId.valid(account)) throw const DraftFailure(DraftIssue.noAccount);
  if (id < 2 || id > 0xffffffff || timestamp <= 0 || timestamp > 0xffffffff) {
    throw const FormatException('Invalid private build metadata');
  }
  final details = _Writer();
  for (final group in build.groups) {
    final section = _Writer();
    for (final item in group.items) {
      section.message(1, _Writer()..integer(1, item));
    }
    section
      ..text(2, group.name)
      ..text(3, group.note)
      ..decimal(4, group.items.length <= 6 ? 600 : 1000);
    if (group.items.length > 10) {
      section.decimal(5, 145.0 * ((group.items.length + 9) ~/ 10));
    }
    if (group.optional) section.integer(6, 1);
    details.message(1, section);
  }
  if (build.steps.isNotEmpty) {
    final order = _Writer();
    for (final step in build.steps) {
      final unlock = step.cost == 0;
      order.message(
        1,
        _Writer()
          ..integer(1, step.skill)
          ..integer(2, unlock ? 2 : 1)
          ..integer(3, unlock ? -1 : -step.cost),
      );
    }
    details.message(2, order);
  }
  final message =
      (_Writer()
            ..integer(1, id)
            ..integer(2, build.hero)
            ..integer(3, account)
            ..integer(4, timestamp)
            ..text(5, build.name)
            ..text(6, '')
            ..integer(7, build.language == AppLanguage.zh ? 6 : 0)
            ..integer(8, 0)
            ..message(10, details))
          .finish();
  if (message.length > 16000) throw const DraftFailure(DraftIssue.tooLarge);
  return (_Writer()
        .._bytes(1, message)
        ..text(2, '')
        ..integer(3, 0)
        ..integer(8, 0))
      .finish();
}
