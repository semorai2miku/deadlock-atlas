import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/src/app/luma_app.dart';

void main() {
  runApp(const ProviderScope(child: LumaApp()));
}
