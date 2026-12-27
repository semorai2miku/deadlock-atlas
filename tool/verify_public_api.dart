// 手动联网验收。使用刚收录的公开对局，运行结束关闭内存库，不输出玩家资料。
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/app/wiki_sync.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/loadout.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/update_journal.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/atlas_storage/wiki_shelf.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/community_feed.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/deadlock/release_feed.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/storage.dart';

void main() {
  late LumaDatabase db;
  late DioDocumentClient http;
  late ResourceCache cache;
  late DeadlockApi api;
  late JournalController book;
  late DriftJournal archive;

  Future<T> read<T>(QuerySource<T> query) async =>
      (await query.open().last).value;
  setUp(() {
    db = LumaDatabase(NativeDatabase.memory());
    http = DioDocumentClient();
    final thumbnails = ThumbnailClient(
      GameDocuments(http),
      mapImage: DeadlockApi.streetMap,
    );
    cache = ResourceCache(DriftDocuments(db), thumbnails);
    api = DeadlockApi(cache);
    archive = DriftJournal(db);
    book = JournalController(archive, UpdateFeed(thumbnails));
    addTearDown(() async {
      book.dispose();
      thumbnails.close();
      http.close();
      await db.close();
    });
  });

  test('三路街区底图与图标共用有限缓存', () async {
    final resource = PublicResource(Uri.parse(DeadlockApi.streetMap));
    final result = await cache.load(resource);
    final bytes = base64Decode(jsonDecode(result.document.body) as String);
    expect(bytes.length, greaterThan(4096));
    expect(await cache.read(resource), isNotNull);
    if (const bool.fromEnvironment('ATLAS_PREVIEW_IMAGES')) {
      final file = File('build/preview-icons.json');
      final local = file.existsSync()
          ? jsonDecode(await file.readAsString()) as Map<String, dynamic>
          : <String, dynamic>{};
      local[resource.key] = result.document.body;
      await file.writeAsString(jsonEncode(local));
    }
    debugPrint('街道底图 · ${bytes.length} 字节');
  });

  test('赛后地图从公开对局读取采样并复用缓存', () async {
    const requested = int.fromEnvironment('ATLAS_REPLAY');
    final id = requested > 0 ? requested : (await read(api.latest())).first.id;
    final query = api.replay(id);
    final replay = await read(query);
    expect(replay.match, id);
    expect(replay.supported, isTrue);
    final tracks = replay.tracks.where((t) => t.length > 0);
    expect(tracks, isNotEmpty);
    expect(tracks.map((t) => t.team).toSet(), {0, 1});
    final local = await cache.read(query.resource);
    expect(local, isNotNull);
    expect(local!.body, isNot(contains('account_id')));
    expect((await read(query)).tracks.length, replay.tracks.length);
    debugPrint(
      '三路地图 · ${tracks.length} 条轨迹 · ${replay.deaths.length} 次阵亡 · ${local.body.length} 字节',
    );
  });

  test('官方公告与中文正文存入独立归档，可从数据库读取', () async {
    await book.start();
    expect(book.officialError, isNull);
    expect(book.storageError, isFalse);
    final log = book.journal;
    final saved = await archive.read();
    expect(log.official, isNotEmpty);
    expect(book.chineseError, isNull);
    final translated = saved.where((e) => e.chinese);
    expect(translated, isNotEmpty);
    expect(translated, hasLength(log.chineseCount));
    expect(translated.any((item) => item.text.isNotEmpty), isTrue);
    final pairs = log.official.where((o) => log.translation(o) != null);
    expect(pairs, isNotEmpty);
    for (final original in pairs) {
      expect(log.translation(original)!.original, original.original);
    }
    debugPrint(
      '本地存档 ${log.official.length} 条 · Steam 官方中文 ${translated.length} 条 · 可中英对照 ${pairs.length} 条',
    );
  });

  test('天梯排行按赛季生成独立的亚洲百人榜', () async {
    final seasons = await read(api.rankedSeasons());
    expect(seasons, isNotEmpty);
    for (final hero in [null, 1]) {
      final query = api.leaderboard(
        LadderFilter(seasons.first, region: LadderRegion.asia, hero: hero),
      );
      final result = await read(query);
      final ids = result.entries.map((p) => p.account).toSet();
      debugPrint(
        '${seasons.first.label} · ${hero == null ? "全局" : "英雄 $hero"} · 亚洲 ${ids.length} / 已核对 ${result.scanned} 人',
      );
      expect(ids, hasLength(LadderFilter.limit));
      expect(result.entries.first.position, 1);
      expect(result.entries.last.position, LadderFilter.limit);
      expect(result.scanned, greaterThan(LadderFilter.limit));
      final regions = await read(api.ladderRegions(ids));
      expect(regions, hasLength(ids.length));
      expect(regions.values, everyElement(LadderRegion.asia));
    }
  }, timeout: const Timeout(Duration(minutes: 7)));

  test('比利英雄排行可以取回当前测试赛季的有效名次', () async {
    final season = (await read(api.rankedSeasons())).first;
    final query = api.leaderboard(LadderFilter(season, hero: 72));
    final page = await read(query);
    expect(page.entries, isNotEmpty);
    expect(page.entries.first.position, 1);
    expect(page.entries.length, lessThanOrEqualTo(LadderFilter.limit));
    debugPrint('比利英雄排行返回 ${page.entries.length} 人');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('天梯排行的全局、英雄和账号批量资料可用于战绩与出装复盘', () async {
    final seasons = await read(api.rankedSeasons());
    expect(seasons, isNotEmpty);
    final period = seasons.first;
    final first = await read(api.leaderboard(LadderFilter(period)));
    final world = first.entries;
    expect(world, isNotEmpty);
    if (first.hasNext) {
      final next = await read(api.leaderboard(LadderFilter(period, page: 2)));
      expect(next.entries.first.position, LadderFilter.limit + 1);
    }
    final heroBoard = (await read(
      api.leaderboard(LadderFilter(period, hero: 1)),
    )).entries;
    expect(heroBoard, isNotEmpty);
    final ids = world.map((e) => e.account);
    final profiles = await read(api.ladderProfiles(ids));
    final regions = await read(api.ladderRegions(ids));
    final forms = await read(api.ladderForms(ids, period));
    final heroForms = await read(
      api.ladderForms(heroBoard.map((entry) => entry.account), period),
    );
    expect(profiles, isNotEmpty);
    expect(regions, isNotEmpty);
    expect(forms, isNotEmpty);
    final matched = world
        .where((e) => e.results(forms[e.account], null) != null)
        .length;
    expect(matched, greaterThan(0));
    final heroMatched = heroBoard
        .where((e) => e.results(heroForms[e.account], 1) != null)
        .length;
    expect(heroMatched, greaterThan(0));
    debugPrint(
      '胜负场次一致 · 全局 $matched/${world.length} · 英雄 $heroMatched/${heroBoard.length} · 资料 ${profiles.length} · 地区 ${regions.length}',
    );
    final top = heroBoard.first;
    final history = await read(api.history(top.account));
    final game = history.games
        .where((e) => e.kind == MatchKind.ranked && e.hero == 1)
        .first;
    final match = (await read(api.match(game.id))).single;
    final player = match.players.firstWhere((p) => p.account == top.account);
    expect(match.players.any((p) => p.entryRank?.badge != null), isTrue);
    final ranks = await read(api.participantRanks(match.accounts));
    expect(ranks.keys, everyElement(isIn(match.accounts)));
    expect(ranks.values.any((r) => r.badge != null), isTrue);
    debugPrint(
      '入场段位 ${match.players.where((p) => p.entryRank != null).length} 人，批量段位 ${ranks.length} 人',
    );
    final catalog = await read(api.items());
    final log = Loadout(player.items, catalog);
    expect(log.skills, isNotEmpty);
    final duration = match.seconds!;
    expect(log.at(duration).inventory, isNotEmpty);
    expect(
      log.at(duration ~/ 2).eventIndex,
      lessThan(log.at(duration).eventIndex),
    );
    debugPrint('已验证英雄玩家的天梯战绩、对局、装备和 ${log.skills.length} 次技能变动');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('公开对局、战绩、玩家和头像', () async {
    final matches = await read(api.latest());
    expect(matches, isNotEmpty);
    final match = (await read(api.match(matches.first.id))).single;
    expect(match.players, isNotEmpty);
    expect(match.players.any((p) => p.damage != null), isTrue);
    expect(match.players.any((p) => p.items.isNotEmpty), isTrue);
    expect(match.players.any((p) => p.samples.isNotEmpty), isTrue);
    final player = match.players.firstWhere((p) => p.account != null);
    final account = player.account!;
    final people = await read(
      api.participants(match.players.map((p) => p.account).whereType<int>()),
    );
    expect(
      people.keys,
      everyElement(isIn(match.players.map((p) => p.account))),
    );
    final lookup = api.searchPlayers('Test');
    expect(await read(lookup), isNotEmpty);
    expect(await cache.read(lookup.resource), isNull);
    final history = await read(api.history(account));
    expect(history.recent.length, lessThanOrEqualTo(20));
    expect((await api.history(account).open().first).refreshing, isFalse);
    final profile = api.profile(account);
    await read(profile);
    final saved = await cache.read(profile.resource);
    if (saved != null) expect(saved.body, isNot(contains('"friends"')));
    final rank = await read(api.rank(account));
    expect(rank.tier, greaterThanOrEqualTo(0));
    final distribution = await read(api.distribution());
    expect(distribution.below(92), inInclusiveRange(0, 100));
    final ids = {match.id, ...history.recent.take(9).map((game) => game.id)};
    final stats = await read(api.combat(account, ids));
    expect(stats.keys, everyElement(isIn(ids)));
    expect(stats[match.id]?.damage, player.damage);
    expect(stats[match.id]?.damage, isNotNull);
    final avatar = (await read(profile)).avatar;
    if (avatar != null) {
      expect(
        (await cache.load(PublicResource(Uri.parse(avatar)))).document.body,
        isNotEmpty,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('默认 Steam 头像在 Windows 可用并命中缓存', () async {
    final uri = PublicResource(
      Uri.https(
        'avatars.steamstatic.com',
        '/fef49e7fa7e1997310d705b2a6158ff8dc1cdfeb_medium.jpg',
      ),
    );
    final picture = await cache.load(uri);
    expect(picture.document.body.length, greaterThan(500));
    expect((await cache.read(uri))?.body, picture.document.body);
  });

  test('段位徽章和英雄素材', () async {
    final icon = PublicResource(
      Uri.parse(DeadlockApi.rankIcon(const PlayerRank(9, 2, null))!),
    );
    final medal = (await cache.load(icon)).document;
    expect(medal.body.length, greaterThan(1000));
    final heroes = await read(api.heroes());
    expect(heroes[1]?.icon, isNotNull);
    await cache.load(PublicResource(Uri.parse(heroes[1]!.icon!)));
    if (const bool.fromEnvironment('ATLAS_PREVIEW_IMAGES')) {
      // 截图仅用公开素材与 Steam 的通用默认头像，不保存真实对局、玩家或个人资料。
      final file = File('build/preview-icons.json');
      final snapshots = file.existsSync()
          ? (jsonDecode(await file.readAsString()) as Map)
                .cast<String, String>()
          : const <String, String>{};
      final data = <String, String>{icon.key: medal.body};
      final catalog = api.heroes().resource;
      data[catalog.key] = (await cache.load(catalog)).document.body;
      final items = await read(api.items());
      final itemResource = api.items().resource;
      data[itemResource.key] = (await cache.load(itemResource)).document.body;
      final icons = <String?>{
        'https://avatars.steamstatic.com/fef49e7fa7e1997310d705b2a6158ff8dc1cdfeb_medium.jpg',
        ...heroes.values.map((v) => v.icon),
        DeadlockApi.rankIcon(const PlayerRank(9, 1, null)),
        DeadlockApi.rankIcon(const PlayerRank(11, 6, null)),
        ...items.shop.where((i) => (i.tier ?? 0) <= 2).map((i) => i.image),
        ...items.shop
            .where(
              (i) =>
                  const {'扩容弹匣', '快手连发', '火力渐升', '英雄光环'}.contains(i.name) ||
                  i.components.contains('upgrade_intensifying_clip'),
            )
            .map((i) => i.image),
        ...heroes[1]!.skills.map((s) => items.byName[s]?.image),
        heroes[72]?.card,
        ...?heroes[72]?.skills.map((s) => items.byName[s]?.image),
        items.byName['upgrade_ricochet']?.image,
        for (final badge in [81, 82, 83, 84, 85, 86, 93, 94, 95, 96])
          DeadlockApi.rankIcon(PlayerRank.fromBadge(badge)!),
        ...[
          for (var i = 1; i <= 11; i++)
            DeadlockApi.rankIcon(PlayerRank(i, 0, null), tierOnly: true),
        ],
      }.whereType<String>().toList();
      for (var i = 0; i < icons.length; i += 4) {
        await Future.wait(
          icons.skip(i).take(4).map((url) async {
            final uri = PublicResource(Uri.parse(url));
            try {
              data[uri.key] =
                  snapshots[uri.key] ?? (await cache.load(uri)).document.body;
            } on ResourceFailure {
              // 实际应用同样允许个别图片缺失。
            }
          }),
        );
      }
      expect(data.length, greaterThan(12));
      debugPrint('图鉴 ${items.shop.length} 件，预览公开资源 ${data.length} 项');
      await file.writeAsString(jsonEncode(data));
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('GitHub WIKI 首次安装、内容摘要与条件请求', () async {
    final directory = await Directory.systemTemp.createTemp(
      'atlas-public-wiki-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final shelf = WikiShelf(() async => directory);
    final responses = <bool>[];
    final checks = WikiSync(shelf, DriftPreferences(db), (
      resource, {
      required maxBytes,
      etag,
    }) async {
      final reply = await http.publicFile(
        resource,
        maxBytes: maxBytes,
        etag: etag,
      );
      responses.add(reply.body != null);
      return reply;
    }, api.replaceWiki);
    addTearDown(checks.dispose);
    final expected = WikiEdition.parse(
      File('wiki/atlas.json').readAsStringSync(),
    );
    expect(await checks.check(), WikiCheck.updated);
    expect(shelf.current?.digest, expected.digest);
    expect(api.wiki?.topics(WikiChapter.map), isNotEmpty);
    expect(await checks.check(manual: true), WikiCheck.current);
    expect(responses, [true, false]);
    debugPrint(
      'WIKI ${expected.revision} · ${expected.pages.length} 条 · 200 / 304',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('GitHub 正式发布检查', () async {
    final release = await ReleaseFeed(http, redirect: http.redirect).check();
    const expected = String.fromEnvironment('ATLAS_RELEASE');
    if (expected.isNotEmpty) expect(release?.tag, expected);
    if (release == null) {
      debugPrint('尚无正式版');
      return;
    }
    expect(Project.allows(release.page), isTrue);
    if (expected.isNotEmpty && release.files.isNotEmpty) {
      expect(release.files, unorderedEquals(ReleaseFile.values));
      for (final file in release.files) {
        expect(Project.allows(release.download(file)), isTrue);
      }
    }
    debugPrint(
      '正式版 ${release.tag} · ${release.files.map((file) => file.name(release.version)).join(' / ')}',
    );
  });

  test('热门原始出装和作者公开段位', () async {
    final catalog = await read(api.items());
    final heroes = await read(api.heroes());
    for (final hero in [72, 1]) {
      final page = await read(
        CommunityFeed(
          api,
          catalog,
          hero,
          BuildOrder.popular,
          '',
          0,
          character: heroes[hero],
        ),
      );
      expect(page.fallback, isFalse, reason: '英雄 $hero 未能按选用次数读取');
      expect(page.entries, isNotEmpty);
      final ids = page.entries.map((b) => b.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(
        page.entries.every(
          (guide) =>
              guide.hero == hero &&
              guide.sections
                  .expand((g) => g.items)
                  .every((id) => catalog.byId[id]?.inShop == true),
        ),
        isTrue,
      );
      final stats = ids.map((id) => page.usage[id]!).toList();
      expect([...stats]..sort(BuildUse.compare), stats);
      final authors = page.entries
          .map((g) => g.author)
          .whereType<int>()
          .toSet();
      final profiles = await read(api.buildAuthors(authors));
      final ranks = await read(api.authorRanks(authors));
      expect(profiles.keys, isNotEmpty);
      expect(authors.containsAll(profiles.keys), isTrue);
      expect(authors.containsAll(ranks.keys), isTrue);
      debugPrint(
        '英雄 $hero · ${page.entries.length} 套 / ${page.usage.length} 候选 · ${profiles.length} 名作者，${ranks.length} 个公开段位 · 最多 ${stats.first.results.total} 场',
      );
    }
    final examples = await read(
      api.publishedBuilds(72, [613001, 543610, 483011, 851710, 696713]),
    );
    final authors = examples.map((g) => g.author).whereType<int>().toSet();
    if (authors.isNotEmpty) {
      final profiles = await read(api.buildAuthors(authors));
      final ranks = await read(api.authorRanks(authors));
      for (final g in examples) {
        expect(g.hero, 72);
        debugPrint(
          '${g.id} · ${g.title} · ${profiles[g.author]?.name} · ${ranks[g.author]?.badge} · ${g.steps.length} 步加点',
        );
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('英雄、装备统计和热门社区方案', () async {
    final catalog = await read(api.items());
    expect(catalog.shop, isNotEmpty);
    final heroes = await read(api.heroes());
    final mapped = heroes.values
        .where((hero) => catalog.weapons.containsKey(hero.weapon))
        .length;
    expect(mapped, greaterThan(25));
    expect(
      catalog.shop.every((e) => e.kind == ItemKind.standard && e.inShop),
      isTrue,
    );
    expect(catalog.ofKind(ItemKind.enhanced).length, greaterThan(100));
    expect(catalog.ofKind(ItemKind.corrupted).length, greaterThan(50));
    expect(catalog.ofKind(ItemKind.legendary), isNotEmpty);
    // 只输出素材覆盖数量，便于手动核查版本变化。
    debugPrint(
      '素材覆盖 · 主武器 $mapped/${heroes.length}  · ${[for (final category in ItemKind.values) "${category.title} ${catalog.ofKind(category).length}"].join("  ")}',
    );
    debugPrint(
      '素材文档字符数 ${(await cache.read(api.items().resource))?.body.length}',
    );
    final patches = PatchPeriod.from(await read(api.updates(chinese: false)));
    expect(patches.length, greaterThan(1));
    final patch = patches.firstWhere(
      (p) => p.started(DateTime.now().subtract(const Duration(hours: 1))),
    );
    final scope = MetaQuery(patch);
    final samples = await read(api.heroStats(scope));
    expect(samples.length, greaterThan(10));
    final equipment = await read(api.equipmentStats(1, scope));
    expect(equipment.any((e) => catalog.byId[e.item]?.inShop == true), isTrue);
    final selected = MetaQuery(patches[1], ranks: RankSpan(91, 116));
    final tierSamples = await read(api.heroStats(selected));
    expect(tierSamples, isNotEmpty);
    final tierItems = await read(
      api.equipmentStats(tierSamples.first.hero, selected),
    );
    expect(tierItems, isNotEmpty);
    final guides = (await read(api.builds(1))).entries;
    final ordered = communityGuides(
      guides,
      BuildOrder.favorites,
      catalog: catalog,
    );
    expect(ordered, isNotEmpty);
    final listing = (await CommunityFeed(
      api,
      catalog,
      1,
      BuildOrder.favorites,
      '',
      0,
    ).open().last).value;
    expect(listing.entries.length, greaterThanOrEqualTo(ordered.length));
    expect(listing.entries.first.id, ordered.first.id);
    debugPrint('自动补齐后 ${listing.entries.length} 套，后续偏移 ${listing.nextStart}');
    final ref = ordered.first;
    expect(ref.favorites, greaterThan(0));
    debugPrint(
      '热门社区出装 · 可用 ${ordered.length}/${guides.length} · 首项总收藏 ${ref.favorites}',
    );
    final exact = (await read(api.builds(2, search: '#${ref.id}'))).entries;
    final match = exact.firstWhere((g) => g.hero == ref.hero && g.id == ref.id);
    expect(match.title, ref.title);
    expect(match.sections.map((e) => e.name), ref.sections.map((e) => e.name));
    expect(match.hero, 1);
    expect(guides, isNotEmpty);
    expect(
      guides.any((g) => g.unlocks.isNotEmpty && g.levels.isNotEmpty),
      isTrue,
    );
    expect(
      guides.first.sections
          .expand((s) => s.items)
          .any(catalog.byId.containsKey),
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
