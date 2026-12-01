import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/services/watch_pulse.dart';

void main() {
  final now = DateTime.utc(2026, 11, 9, 12);
  Map<String, dynamic> sample({
    double value = 210,
    String quality = 'ACCURACY_HIGH',
    Duration age = const Duration(seconds: 5),
  }) => {
    'latest_heart_rate_bpm': value,
    'latest_heart_rate_at': now.subtract(age).toIso8601String(),
    'latest_heart_rate_source': 'measure',
    'latest_heart_rate_sensor_status': quality,
    'measurement_state': 'idle',
  };
  test('a high reading is preserved without inventing a lower pulse', () {
    expect(WatchPulse.fromStatus(sample(), now)?.bpm, 210);
  });
  test('unknown sensor accuracy is explicitly marked', () {
    expect(
      WatchPulse.fromStatus(sample(quality: 'UNKNOWN'), now)?.qualityUnknown,
      isTrue,
    );
  });
  test(
    'cached legacy, stale and future observations are not current pulse',
    () {
      expect(
        WatchPulse.fromStatus(
          sample()..remove('latest_heart_rate_source'),
          now,
        ),
        isNull,
      );
      expect(
        WatchPulse.fromStatus(sample(age: const Duration(seconds: 61)), now),
        isNull,
      );
      expect(
        WatchPulse.fromStatus(sample(age: const Duration(seconds: -1)), now),
        isNull,
      );
    },
  );
  test('low quality and off-wrist status do not show a previous pulse', () {
    for (final quality in ['ACCURACY_LOW', 'UNRELIABLE', 'NO_CONTACT']) {
      expect(WatchPulse.fromStatus(sample(quality: quality), now), isNull);
    }
    expect(
      WatchPulse.fromStatus(
        sample()..['measurement_state'] = 'UNAVAILABLE_DEVICE_OFF_BODY',
        now,
      ),
      isNull,
    );
    expect(
      WatchPulse.fromStatus(
        sample()
          ..['heart_rate_observation_at'] = now.toIso8601String()
          ..['heart_rate_observation_status'] = 'NO_CONTACT',
        now,
      ),
      isNull,
    );
  });
  test('new measurement does not reuse an earlier reading', () {
    expect(WatchPulse.fromStatus(sample(), now, notBefore: now), isNull);
  });
}
