import 'dart:io';
import 'dart:isolate';

import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/atlas_storage/wiki_import.dart';

/// Keep the installed book immutable. A new revision replaces the older of two
/// local copies, so Windows never has to rename the file currently being read.
final class WikiShelf {
  WikiShelf(this._directory, {String? bundled, this._extract})
    : _book = bundled == null ? null : WikiArchive.open(bundled);

  final Future<Directory> Function() _directory;
  final Future<String?> Function()? _extract;
  WikiArchive? _book;
  WikiArchive? get current => _book;
  bool _closed = false;
  int? _active;
  Directory? _root;

  Future<void> restore() async {
    if (_closed || _root != null) return;
    final dir = await _directory();
    if (_closed) return;
    await dir.create(recursive: true);
    final path = dir.path;
    final bundled = await _extract?.call();
    if (_closed) return;
    if (bundled != null) _book ??= WikiArchive.open(bundled);
    final available = await Isolate.run(() => _localBooks(path));
    if (_closed) return;
    _root = dir;
    for (final entry in available) {
      if (entry.revision > (_book?.revision ?? 0) &&
          _activate(entry.slot, entry.revision)) {
        break;
      }
    }
  }

  Future<bool> install(String text) async {
    await restore();
    if (_closed) return false;
    final path = _root!.path;
    final revision = _book?.revision ?? 0;
    final digest = _book?.digest;
    final target = _active == 0 ? 1 : 0;
    final next = await Isolate.run(
      () => _stage(path, target, text, revision, digest),
    );
    if (next == null || _closed) return false;
    if (!_activate(target, next)) throw const FormatException('WIKI open');
    return true;
  }

  bool _activate(int slot, int expected) {
    final candidate = WikiArchive.open(_file(_root!.path, slot));
    if (candidate == null || candidate.revision != expected) {
      candidate?.close();
      return false;
    }
    final previous = _book;
    _active = slot;
    _book = candidate;
    previous?.close();
    return true;
  }

  void close() {
    _closed = true;
    _book?.close();
    _book = null;
  }
}

String _file(String root, int slot) => '$root/atlas-wiki-$slot.sqlite';

List<({int slot, int revision})> _localBooks(String path) {
  final found = <({int slot, int revision})>[];
  for (final slot in [0, 1]) {
    final book = WikiArchive.open(_file(path, slot), verify: true);
    if (book == null) continue;
    found.add((slot: slot, revision: book.revision));
    book.close();
  }
  return found..sort((a, b) => b.revision.compareTo(a.revision));
}

int? _stage(String path, int slot, String text, int revision, String? digest) {
  final edition = WikiEdition.parse(text);
  if (edition.digest == digest) return null;
  if (edition.revision <= revision) {
    throw const FormatException('WIKI revision must advance');
  }
  final lock = File('$path/atlas-wiki.lock').openSync(mode: FileMode.append);
  try {
    lock.lockSync();
    // Another process may have advanced the same slot while this download ran.
    if (_localBooks(path).any((item) => item.revision >= edition.revision)) {
      throw const FormatException('WIKI changed on disk');
    }
    final staging = File('$path/atlas-wiki.tmp');
    if (staging.existsSync()) staging.deleteSync();
    try {
      writeWikiArchive(staging.path, edition);
      staging.renameSync(_file(path, slot));
    } finally {
      if (staging.existsSync()) staging.deleteSync();
    }
  } finally {
    lock.closeSync();
  }
  return edition.revision;
}
