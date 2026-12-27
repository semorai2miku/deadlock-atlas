import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/l10n/language.dart';

import 'sample_feeds.dart';

/// 测试和截图都使用此版本实际发布的数据，不以网络上的新版覆盖断言。
void seedGuide(MemoryDocuments documents, WikiBook book) {
  final api = DeadlockApi(
    ResourceCache(documents, GameDocuments(SampleFeeds())),
  );
  final now = DateTime.now().toUtc();
  for (final language in AppLanguage.values) {
    api.useLanguage(language);
    for (final (route, key) in [
      ('assets/items', api.items().resource.key),
      ('assets/heroes', api.heroes().resource.key),
    ]) {
      documents.values[key] = CachedDocument(
        body: book.localized(language).catalog(route)!.body,
        checkedAt: now,
        expiresAt: now.add(const Duration(hours: 1)),
        lifetime: const Duration(hours: 1),
      );
    }
  }
}
