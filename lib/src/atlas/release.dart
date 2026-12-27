/// Project-owned links. Release responses never supply a navigation target.
abstract final class Project {
  static const author = 'semorai2miku';
  static const qq = '2503691917';
  static const repository = '$author/deadlock-atlas';
  static const _source = 'https://github.com/$repository';
  static final github = Uri.parse('https://github.com/$author');
  static final bilibili = Uri.parse('https://space.bilibili.com/1497758558');
  static final source = Uri.parse(_source);
  static final ui = Uri.parse('https://github.com/$author/luma-ui');
  static final releases = Uri.parse('$_source/releases');
  static final license = Uri.parse('$_source/blob/main/LICENSE');

  static bool allows(Uri uri) {
    if ({github, bilibili, source, ui, releases, license}.contains(uri)) {
      return true;
    }
    final tag = uri.pathSegments.elementAtOrNull(4);
    if (tag == null) return false;
    final version = ReleaseVersion.parse(tag);
    if (version == null) return false;
    final target = AppRelease._(tag, version, const {});
    return uri == target.page ||
        ReleaseFile.values.any((file) => uri == target.download(file));
  }
}

final class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(this.major, this.minor, this.patch);
  final int major, minor, patch;

  static final _pattern = RegExp(
    r'^v?(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})$',
  );
  static ReleaseVersion? parse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final parts = [
      for (final index in [1, 2, 3]) int.parse(match[index]!),
    ];
    if (parts.any((part) => part > 65535)) return null;
    return ReleaseVersion(parts[0], parts[1], parts[2]);
  }

  @override
  int compareTo(ReleaseVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';
}

enum ReleaseFile {
  setup('Setup-x64.exe'),
  android('android.apk');

  const ReleaseFile(this.suffix);
  final String suffix;
  String name(ReleaseVersion version) => 'Deadlock-Atlas-$version-$suffix';
}

final class AppRelease {
  const AppRelease._(
    this.tag,
    this.version,
    this.files, [
    this.notes = '',
    this.setupSize,
    this.setupDigest,
  ]);
  final String tag;
  final ReleaseVersion version;
  final Set<ReleaseFile> files;
  final String notes;
  final int? setupSize;
  final String? setupDigest;
  Uri get checksums =>
      Uri.parse('${Project.releases}/download/$tag/SHA256SUMS.txt');

  /// A short native preview of the release highlights. Never interpret HTML
  /// or open a URL from the release body.
  List<String> highlights({required bool english}) {
    final blocks = <String, List<String>>{};
    var section = '';
    for (final row in notes.split('\n')) {
      final text = row.trim();
      if (text.startsWith('#')) {
        final header = text.replaceFirst(RegExp(r'^#+\s*'), '').toLowerCase();
        section = switch (header) {
          '本版变化' || '更新内容' || '更新日志' => 'zh',
          'changes' || "what's new" || 'highlights' => 'en',
          _ => '',
        };
        continue;
      }
      if (!text.startsWith('- ') && !text.startsWith('* ')) continue;
      final group = blocks[section] ??= [];
      if (group.length >= 3) continue;
      final plain = text
          .substring(2)
          .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
          .replaceAll(RegExp(r'https?://\S+|<[^>]*>|[\x60*]'), '')
          .trim();
      if (plain.isNotEmpty) group.add(plain);
    }
    return blocks[english ? 'en' : 'zh'] ?? blocks[''] ?? const [];
  }

  Uri get page => Uri.parse('${Project.releases}/tag/$tag');
  Uri download(ReleaseFile file) =>
      Uri.parse('${Project.releases}/download/$tag/${file.name(version)}');

  static AppRelease? fromPage(Uri page) {
    if (page.pathSegments.isEmpty) return null;
    final tag = page.pathSegments.last;
    final version = ReleaseVersion.parse(tag);
    if (version == null) return null;
    final release = AppRelease._(tag, version, const {});
    return page == release.page ? release : null;
  }

  static AppRelease? fromJson(Object? value) {
    if (value case {
      'tag_name': final String tag,
      'draft': final bool draft,
      'prerelease': final bool preview,
      'assets': final List<dynamic> assets,
    }) {
      if (draft || preview) return null;
      final version = ReleaseVersion.parse(tag);
      if (version != null) {
        final names = <String>{
          for (final asset in assets)
            if (asset
                case {
                  'name': final String name,
                  'state': 'uploaded',
                  'size': final int size,
                }
                when size > 0)
              name,
        };
        final setup = assets
            .whereType<Map<String, dynamic>>()
            .where(
              (asset) =>
                  asset['name'] == ReleaseFile.setup.name(version) &&
                  asset['state'] == 'uploaded',
            )
            .singleOrNull;
        final hash = setup?['digest'];
        final size = setup?['size'];
        if (hash != null &&
            (hash is! String ||
                !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(hash))) {
          throw const FormatException('Invalid installer digest');
        }
        final body = value['body'];
        final notes = body is String && body.length <= 65536 ? body : '';
        return AppRelease._(
          tag,
          version,
          {
            for (final file in ReleaseFile.values)
              if (names.contains(file.name(version))) file,
          },
          notes,
          size is int && size > 0 ? size : null,
          hash is String ? hash.substring(7).toLowerCase() : null,
        );
      }
    }
    throw const FormatException('Invalid release');
  }
}

/// One explicit update attempt. The caller owns the cancellation lifetime.
abstract interface class SetupTransfer {
  Future<void> install(
    AppRelease release,
    void Function(double? fraction) progress,
  );
  void cancel();
}

enum SetupFailure implements Exception { network, invalid, launch, cancelled }
