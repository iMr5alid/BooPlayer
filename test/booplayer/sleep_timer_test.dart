import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/playback/sleep_timer_controller.dart';
import 'package:moonfin/ui/screens/playback/amber_osd.dart';
import 'package:moonfin/ui/screens/playback/osd_buttons.dart';
import 'package:playback_core/playback_core.dart';
import 'package:server_core/server_core.dart' show AppScope;

void main() {
  tearDown(() => AppScope.current = const AppScope.everything());

  testWidgets('a countdown only runs while the video does, then stops it', (
    tester,
  ) async {
    final manager = PlaybackManager();
    final timer = SleepTimerController(manager);
    addTearDown(timer.dispose);
    var ended = 0;
    timer.onExpired.listen((_) => ended++);

    timer.startDuration(const Duration(minutes: 15));
    await tester.pump(const Duration(minutes: 5));
    // Nothing is playing, so no time has gone.
    expect(timer.remaining, const Duration(minutes: 15));

    manager.state.setPlaying(true);
    await tester.pump(const Duration(minutes: 5));
    expect(timer.remaining, const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 10));
    expect(ended, 1);
    expect(timer.isActive, isFalse);
  });

  test('the end of this video is forgotten once another one is picked', () async {
    final manager = PlaybackManager();
    final timer = SleepTimerController(manager);
    addTearDown(timer.dispose);
    manager.queueService.setQueue(['one', 'two']);
    await pumpEventQueue();

    timer.startEndOfVideo();
    expect(timer.mode, SleepTimerMode.endOfVideo);
    manager.queueService.next();
    await pumpEventQueue();
    expect(timer.mode, SleepTimerMode.off);
  });

  test("only this app's own controls offer the timer", () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(OsdButton.sleepTimer.isOffered, isFalse);
    AppScope.current = const AppScope.embyPlayer();
    expect(OsdButton.sleepTimer.isOffered, isTrue);
    expect(amberOsdOrder, contains(OsdButton.sleepTimer));
  });
}
