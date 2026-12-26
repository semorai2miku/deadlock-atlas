import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/src/app/atlas_app.dart';
import 'package:luma/src/app/luma_app.dart';

void main() {
  const gallery = bool.fromEnvironment('LUMA_GALLERY');
  runApp(const ProviderScope(child: gallery ? LumaApp() : AtlasApp()));
}
