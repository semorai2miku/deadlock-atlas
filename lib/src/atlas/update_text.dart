/// 展示时按原文换行分段。保留原始纯文本，便于全文检索和以后调整排版。
enum NoteStyle { heading, bullet, paragraph }

final class NoteLine {
  const NoteLine(this.style, this.text, {this.label});
  final NoteStyle style;
  final String text;
  final String? label;

  static final _bullet = RegExp(r'^(?:[•·●▪◆]|[-–—*]\s+)\s*');
  static final _section = RegExp(r'^[一二三四五六七八九十百\d]{1,4}、');
  static final _label = RegExp(r'^(.{1,16}?)[：:]\s*(.+)$');
  static final _punctuation = RegExp(r'[。，、！？；：,.:;!?\d%]');

  static List<NoteLine> parse(String input) {
    final lines = input
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final result = <NoteLine>[];
    for (final (i, line) in lines.indexed) {
      final bullet = _bullet.hasMatch(line);
      final text = line.replaceFirst(_bullet, '');
      if (text.isEmpty) continue;
      final pair = _label.firstMatch(text);
      final title =
          _section.hasMatch(text) ||
          text.startsWith('【') && text.endsWith('】') ||
          text.startsWith('[') && text.endsWith(']');
      final header =
          !bullet &&
          i + 1 < lines.length &&
          text.length <= 32 &&
          (title ||
              text.endsWith('：') ||
              text.endsWith(':') ||
              (!_punctuation.hasMatch(text) &&
                  (text.length <= 14 || _bullet.hasMatch(lines[i + 1]))));
      if (header) {
        result.add(NoteLine(NoteStyle.heading, text));
      } else if (pair != null && !RegExp(r'[。，,。!?]|\d$').hasMatch(pair[1]!)) {
        result.add(
          NoteLine(
            bullet ? NoteStyle.bullet : NoteStyle.paragraph,
            pair[2]!,
            label: pair[1],
          ),
        );
      } else {
        result.add(
          NoteLine(bullet ? NoteStyle.bullet : NoteStyle.paragraph, text),
        );
      }
    }
    return result;
  }
}
