import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/stall_offer.dart';

void main() {
  test('a step down is a small one', () {
    expect(gentleStepDown(200000000), 160);
    expect(gentleStepDown(84000000), 60);
    expect(gentleStepDown(60000000), 40);
    expect(gentleStepDown(25000000), 20);
    expect(gentleStepDown(8000000), 6);
    // Never less than half of what the stream has now.
    for (var mbps = 4; mbps <= 250; mbps++) {
      final step = gentleStepDown(mbps * 1000000)!;
      expect(step, lessThan(mbps));
      expect(step * 2, greaterThanOrEqualTo(mbps), reason: '$mbps to $step');
    }
  });

  test('there is nothing to offer under the lowest one', () {
    expect(gentleStepDown(2000000), isNull);
  });

  void run(StallOffer offer, int seconds, {required bool waiting}) {
    for (var i = 0; i < seconds; i++) {
      offer.tick(waiting: waiting, rateBps: 84000000);
    }
  }

  test('half a minute of waiting brings the offer', () {
    final offer = StallOffer();
    run(offer, 29, waiting: true);
    expect(offer.offerMbps, isNull);
    expect(offer.tick(waiting: true, rateBps: 84000000), isTrue);
    expect(offer.offerMbps, 60);
  });

  test('short stops one after another count together', () {
    final offer = StallOffer();
    for (var i = 0; i < 4; i++) {
      run(offer, 8, waiting: true);
      run(offer, 10, waiting: false);
    }
    // The fourth stop reached half a minute, and ten seconds of picture isn't
    // enough to call it over.
    expect(offer.offerMbps, 60);
    run(offer, 5, waiting: false);
    expect(offer.offerMbps, isNull);
  });

  test('stops far apart are left alone', () {
    final offer = StallOffer();
    for (var i = 0; i < 10; i++) {
      run(offer, 5, waiting: true);
      run(offer, 60, waiting: false);
      expect(offer.offerMbps, isNull);
    }
  });

  test('a no is kept for a while', () {
    final offer = StallOffer();
    run(offer, 30, waiting: true);
    offer.decline();
    expect(offer.offerMbps, isNull);
    run(offer, StallOffer.quiet.inSeconds - 1, waiting: true);
    expect(offer.offerMbps, isNull);
    run(offer, 2, waiting: true);
    expect(offer.offerMbps, 60);
  });

  test('another video starts the count over', () {
    final offer = StallOffer();
    run(offer, 25, waiting: true);
    offer.reset();
    run(offer, 25, waiting: true);
    expect(offer.offerMbps, isNull);
  });
}
