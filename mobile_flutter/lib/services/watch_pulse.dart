import 'edge_sensor_filter.dart';

/// A current sensor observation, not a clinically validated health assessment.
class WatchPulse {
  final int bpm;
  final DateTime measuredAt;
  final bool qualityUnknown;
  const WatchPulse(this.bpm, this.measuredAt, this.qualityUnknown);

  static WatchPulse? fromStatus(
    Map<String, dynamic> status,
    DateTime now, {
    DateTime? notBefore,
  }) {
    final raw = status['latest_heart_rate_bpm'];
    final time = DateTime.tryParse('${status['latest_heart_rate_at']}');
    final source = status['latest_heart_rate_source'];
    final accuracy = '${status['latest_heart_rate_sensor_status']}';
    final observationAt = DateTime.tryParse(
      '${status['heart_rate_observation_at']}',
    );
    final observationStatus = status['heart_rate_observation_status'];
    if (time != null &&
        observationAt != null &&
        !observationAt.isBefore(time) &&
        {
          'NO_CONTACT',
          'UNRELIABLE',
          'ACCURACY_LOW',
        }.contains(observationStatus)) {
      return null;
    }
    final state = '${status['measurement_state']}';
    if (state == 'check_contact' ||
        state.contains('OFF_BODY') ||
        raw is! num ||
        !raw.isFinite ||
        time == null ||
        (source != 'measure' && source != 'passive')) {
      return null;
    }
    final age = now.difference(time);
    if (age.isNegative ||
        age > const Duration(seconds: 60) ||
        (notBefore != null && time.isBefore(notBefore)) ||
        !EdgeSensorFilter.isValidHeartRate(raw.toDouble())) {
      return null;
    }
    if (!{'ACCURACY_HIGH', 'ACCURACY_MEDIUM', 'UNKNOWN'}.contains(accuracy)) {
      return null;
    }
    return WatchPulse(raw.round(), time, accuracy == 'UNKNOWN');
  }
}
