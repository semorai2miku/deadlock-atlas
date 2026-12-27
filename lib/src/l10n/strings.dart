import 'package:flutter/widgets.dart';
import 'package:luma/src/l10n/generated/atlas_strings.dart';

export 'package:luma/src/l10n/generated/atlas_strings.dart' show AtlasStrings;

extension AtlasLocale on BuildContext {
  // Standalone component previews may only provide the Material delegates.
  AtlasStrings get l10n =>
      Localizations.of<AtlasStrings>(this, AtlasStrings) ??
      lookupAtlasStrings(const Locale('zh'));
  bool get isEnglish => l10n.localeName == 'en';
}
