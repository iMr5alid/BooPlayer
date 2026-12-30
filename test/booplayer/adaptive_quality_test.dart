import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/booplayer/adaptive_quality.dart';

void main() {
  const policy = BooAdaptiveQuality(
    wifiCapBps: 80000000,
    cellularCapBps: 8000000,
  );

  test('cellular cap applies on cellular', () {
    expect(policy.capFor(BooNetwork.cellular), 8000000);
    expect(policy.capFor(BooNetwork.wifi), 80000000);
  });

  test('steps down after repeated buffering', () {
    expect(
      policy.afterBuffering(
        network: BooNetwork.wifi,
        currentCapBps: 80000000,
        bufferEvents: 2,
      ),
      40000000,
    );
  });

  test('single stall does not step down', () {
    expect(
      policy.afterBuffering(
        network: BooNetwork.wifi,
        currentCapBps: 80000000,
        bufferEvents: 1,
      ),
      80000000,
    );
  });
}
