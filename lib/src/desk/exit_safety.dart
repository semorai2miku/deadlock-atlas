import 'package:flutter/widgets.dart';
import 'package:luma/src/desk/state.dart';

/// A retained tab can still have an unsaved edit even if another tab is open.
mixin ExitGuard<T extends StatefulWidget> on State<T> {
  AtlasState? _host;

  ExitSafety get exitSafety;

  ExitSafety _inspect() => exitSafety;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = AtlasScope.read(context);
    if (identical(host, _host)) return;
    _host?.exitChecks.remove(_inspect);
    _host = host..exitChecks.add(_inspect);
  }

  @override
  void dispose() {
    _host?.exitChecks.remove(_inspect);
    super.dispose();
  }
}
