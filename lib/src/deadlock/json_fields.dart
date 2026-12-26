typedef Json = Map<String, dynamic>;

List<Json> rows(Object? value) {
  if (value is! List) throw const FormatException('需要列表');
  return value.map((item) {
    if (item is! Json) throw const FormatException('列表项格式不符');
    return item;
  }).toList();
}

Json fields(Object? value) => value is Json ? value : const {};
int? number(Object? value) => value is int ? value : null;
int positive(Object? value) {
  if (value is int && value > 0) return value;
  throw const FormatException('编号无效');
}

String plain(Object? value) {
  if (value is! String) return '';
  return value
      .replaceAll(
        RegExp(r'<svg\b[^>]*>.*?</svg>', dotAll: true, caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'[\x00-\x09\x0b-\x1f\u202a-\u202e\u2066-\u2069]'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}

DateTime? instant(Object? value) {
  if (value is int && value > 0 && value < 10000000000) {
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }
  if (value is String) {
    final result = DateTime.tryParse(value);
    if (result != null && result.isUtc) return result;
    return DateTime.tryParse('${value}Z');
  }
  return null;
}

Json pick(Json row, List<String> keys) => {
  for (final k in keys)
    if (row.containsKey(k)) k: row[k],
};
