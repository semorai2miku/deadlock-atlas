import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/l10n/language.dart';

typedef WikiFields = Map<String, dynamic>;

/// 格式只接受结构化数据。仓库内容不能指定文件路径、SQL 或跳转地址。
/// 在创建 SQLite 文件前交叉校验全部索引，防止局部更新造成两种语言错位。
final class WikiEdition {
  WikiEdition._(
    this.revision,
    this.digest,
    this.sources,
    this.pages,
    this.topics,
    this.catalog,
  );

  static const maxBytes = 8 * 1024 * 1024;
  final int revision;
  final String digest;
  final WikiFields sources;
  final WikiFields pages;
  final WikiFields topics;
  final WikiFields catalog;

  factory WikiEdition.parse(String text) {
    if (text.length > maxBytes) _invalid('size');
    final bytes = utf8.encode(text);
    if (bytes.length > maxBytes) _invalid('size');
    final root = _object(jsonDecode(text));
    if (root['schema'] != 1) _invalid('schema');
    final edition = WikiEdition._(
      _id(root['revision']),
      sha256.convert(bytes).toString(),
      _object(root['sources']),
      _object(root['pages']),
      _object(root['topics']),
      _object(root['catalog']),
    );
    edition._checkSources();
    edition._checkPages();
    edition._checkTopics();
    final zh = edition._checkCatalog('zh');
    final en = edition._checkCatalog('en');
    if (zh.length != en.length ||
        zh.entries.any((row) => en[row.key] != row.value)) {
      _invalid('catalog languages');
    }
    if (edition.catalog.containsKey('map') || edition.revision >= 2026122702) {
      FieldMap.parse(edition.catalog['map']);
    }
    return edition;
  }

  void _checkSources() {
    for (final entry in sources.entries) {
      final source = _object(entry.value);
      _text(entry.key, limit: 180);
      _id(source['revision']);
      final stamp = DateTime.tryParse(_text(source['updated']));
      if (stamp == null || !stamp.isUtc) _invalid('updated');
    }
  }

  static final _key = RegExp(r'^(?:[a-zA-Z0-9_]+|hero/[1-9][0-9]*)$');

  void _checkPages() {
    for (final entry in pages.entries) {
      final page = _object(entry.value);
      if (!_key.hasMatch(entry.key) ||
          !sources.containsKey(page['source']) ||
          !const {'hero', 'skill', 'item'}.contains(page['kind'])) {
        _invalid(entry.key);
      }
      for (final language in AppLanguage.values) {
        final body = _object(page[language.name]);
        _text(body['name'], limit: 180);
        if (page['kind'] == 'hero') {
          final weapon = _object(body['weapon']);
          _text(weapon['name']);
          _text(weapon['note']);
          _text(body['summary']);
        } else if (body.containsKey('weapon')) {
          _invalid('weapon');
        }
        if (body.containsKey('summary')) _text(body['summary']);
        for (final field in ['notes', 'tags', 'traits', 'hidden']) {
          if (!body.containsKey(field)) continue;
          for (final line in _list(body[field])) {
            _text(line);
          }
        }
        for (final field in ['values', 'headers']) {
          if (!body.containsKey(field)) continue;
          for (final value in _list(body[field])) {
            final metric = _object(value);
            _text(metric['label']);
            _text(metric['value']);
            for (final key in ['key', 'detail']) {
              if (metric[key] != null && metric[key] is! String) _invalid(key);
            }
            if (metric['tone'] != null &&
                !MetricTone.values.asNameMap().containsKey(metric['tone'])) {
              _invalid('tone');
            }
          }
        }
      }
    }
  }

  void _checkTopics() {
    final ids = <String>{};
    for (final chapter in WikiChapter.values) {
      for (final value in _list(topics[chapter.name], min: 1)) {
        final topic = _object(value);
        final id = _text(topic['id'], limit: 48);
        if (!RegExp(r'^[a-z][a-z0-9_-]*$').hasMatch(id) || !ids.add(id)) {
          _invalid('topic id');
        }
        for (final title in _list(topic['sources'], min: 1)) {
          if (!sources.containsKey(title)) _invalid('topic source');
        }
        int? count;
        for (final language in AppLanguage.values) {
          final article = _object(topic[language.name]);
          _text(article['title'], limit: 100);
          _text(article['lead']);
          if (topic.containsKey('answer') || article.containsKey('exercise')) {
            if (topic['answer'] is! int ||
                !const {0, 1}.contains(topic['answer'])) {
              _invalid('exercise answer');
            }
            final exercise = _object(article['exercise']);
            _text(exercise['question'], limit: 256);
            _text(exercise['reason'], limit: 512);
            final choices = _list(exercise['choices']);
            if (choices.length != 2 ||
                _text(choices.first, limit: 130) ==
                    _text(choices.last, limit: 130)) {
              _invalid('exercise choices');
            }
          }
          final parts = _list(article['parts'], min: 1);
          count ??= parts.length;
          if (count != parts.length) _invalid('paragraphs');
          for (final part in parts.map(_object)) {
            _text(part['heading'], limit: 120);
            _text(part['body']);
          }
        }
      }
    }
  }

  /// 对齐双语数据的 ID、类别与英雄技能槽，允许两份清单排序不同。
  Map<String, String> _checkCatalog(String language) {
    final records = _object(catalog[language]);
    final index = <String, String>{};
    final seen = <int>{};
    final weapons = <String>{};
    final skills = <String>{};
    var items = 0;
    for (final entry in _list(records['items']).map(_object)) {
      final key = _text(entry['class_name']);
      if (index.containsKey(key) || !_key.hasMatch(key)) _invalid(key);
      if (entry['type'] == 'weapon') {
        _object(entry['weapon_info']);
        weapons.add(key);
        index[key] = 'weapon';
        continue;
      }
      final id = _id(entry['id']);
      if (!seen.add(id)) _invalid('duplicate item id');
      _text(entry['name']);
      for (final field in ['shop_image_webp', 'image_webp']) {
        _image(entry[field]);
      }
      final kind = _object(pages[key])['kind'];
      if (entry['type'] == 'ability' && kind == 'skill') {
        skills.add(key);
        if (_list(entry['levels']).length != 3) _invalid('levels');
      } else if (entry['type'] == 'upgrade' && kind == 'item') {
        items++;
      } else {
        _invalid(key);
      }
      index[key] = '$kind/$id';
    }
    final heroes = _list(records['heroes'], min: 40);
    for (final hero in heroes.map(_object)) {
      final key = 'hero/${_id(hero['id'])}';
      if (_object(pages[key])['kind'] != 'hero' || index.containsKey(key)) {
        _invalid(key);
      }
      _text(hero['name']);
      for (final url in _object(hero['images']).values) {
        _image(url);
      }
      final slots = _object(hero['items']);
      final weapon = _text(slots['weapon_primary']);
      final signature = [
        for (var i = 1; i <= 4; i++) _text(slots['signature$i']),
      ];
      if (!weapons.contains(weapon) ||
          signature.toSet().length != 4 ||
          !skills.containsAll(signature)) {
        _invalid(key);
      }
      index[key] = [weapon, ...signature].join('/');
    }
    if (items < 220 ||
        skills.length != heroes.length * 4 ||
        pages.length != items + skills.length + heroes.length) {
      _invalid('incomplete catalog');
    }
    return index;
  }
}

void _image(Object? url) {
  if (url == null) return;
  if (!_text(url)
      .startsWith('https://assets-bucket.deadlock-api.com/assets-api-res/')) {
    _invalid('image');
  }
}

Never _invalid(String field) => throw FormatException('Invalid WIKI $field');

WikiFields _object(Object? value) =>
    value is WikiFields ? value : _invalid('object');

List<Object?> _list(Object? value, {int min = 0}) =>
    value is List<Object?> && value.length >= min ? value : _invalid('list');

String _text(Object? value, {int limit = 8192}) =>
    value is String &&
        value.trim().isNotEmpty &&
        value.length <= limit &&
        !value.contains('\x00')
    ? value
    : _invalid('text');

int _id(Object? value) => value is int && value > 0 && value < 9007199254740992
    ? value
    : _invalid('id');
