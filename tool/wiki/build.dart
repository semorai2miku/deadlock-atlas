import 'dart:io';

import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/atlas_storage/wiki_import.dart';

/// Reproducible offline build from the same document the installed app reads.
void main() {
  final source = File('wiki/atlas.json');
  final edition = WikiEdition.parse(source.readAsStringSync());
  final output = File('assets/wiki/atlas.sqlite');
  output.parent.createSync(recursive: true);
  final staging = File('${output.path}.$pid.tmp');
  try {
    writeWikiArchive(staging.path, edition);
    staging.renameSync(output.path);
  } finally {
    if (staging.existsSync()) staging.deleteSync();
  }
  stdout.writeln(
    'WIKI ${edition.revision} · ${edition.pages.length} entries · '
    '${output.lengthSync()} bytes · ${edition.digest}',
  );
}
