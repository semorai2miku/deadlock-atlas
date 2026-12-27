import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/src/app/atlas_app.dart';
import 'package:luma/src/app/luma_app.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Deadlock Atlas',
    ], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks(const [
      'Deadlock Atlas · Notices',
    ], await rootBundle.loadString('THIRD_PARTY_NOTICES.md'));
  });
  const gallery = bool.fromEnvironment('LUMA_GALLERY');
  runApp(const ProviderScope(child: gallery ? LumaApp() : AtlasApp()));
}
