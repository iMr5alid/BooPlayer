import 'dart:async';

import 'package:server_core/server_core.dart';

/// The tests cover everything the code can do. The ones about what this app
/// leaves out put [AppScope.embyPlayer] back themselves.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AppScope.current = const AppScope.everything();
  await testMain();
}
