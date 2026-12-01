import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/wmax_3d_icon.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../services/device_credential_store.dart';
import '../services/edge_sensor_filter.dart';
import '../services/watch_pulse.dart';
import '../services/native_health_bridge.dart';

class WatchRuntimeScreen extends StatefulWidget {
  final bool isUzbek;

  const WatchRuntimeScreen({super.key, required this.isUzbek});

  @override
  State<WatchRuntimeScreen> createState() => _WatchRuntimeScreenState();
}

enum _WatchSendState { idle, sending, sent, failed }

enum _SosOutcome { sending, sent, queued, unassigned, failed }

class _WatchRuntimeScreenState extends State<WatchRuntimeScreen>
    with WidgetsBindingObserver {
  static const _patientId = String.fromEnvironment('WMAX_PATIENT_ID');
  String? _deviceToken;

  Timer? _clockTimer;
  Timer? _healthStatusTimer;
  Timer? _sosTimer;
  Timer? _offlineQueueTimer;
  bool _offlineQueueSyncRunning = false;

  DateTime _now = DateTime.now();
  DateTime? _heartRateAt;
  DateTime? _measurementRequestedAt;
  bool _pulseQualityUnknown = false;
  bool _sensorPermission = false;
  bool _measuring = false;
  bool _spotActive = false;
  bool _statusRefreshRunning = false;
  bool _statusRefreshPending = false;
  int _measurementRevision = 0;
  bool _statusUnavailable = false;
  bool _visible = true;
  bool _exerciseBusy = false;
  bool _pairingBusy = false;
  final _scroll = ScrollController();
  DateTime? _activityUpdatedAt;
  Map<IconData, DateTime?> _metricTimes = {};

  String _ageLabel(DateTime? time) {
    if (time == null || time.isAfter(_now)) {
      return widget.isUzbek ? 'Kutilmoqda' : 'Ожидание';
    }
    final age = _now.difference(time);
    if (age.inSeconds < 60) return widget.isUzbek ? 'Hozir' : 'Сейчас';
    return '${age.inMinutes} ${widget.isUzbek ? 'daq' : 'мин'}';
  }

  void _startVisualPolling() {
    _healthStatusTimer?.cancel();
    _healthStatusTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refreshHealthStatus(),
    );
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible) {
      _refreshHealthStatus();
      _startVisualPolling();
    } else {
      _healthStatusTimer?.cancel();
      _clockTimer?.cancel();
    }
  }

  void _backToPulse() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 300,
      ),
      curve: Curves.easeOut,
    );
  }

  String _measurementState = 'idle';
  String? _measurementError;

  Future<void> _measurePulse() async {
    if (_measuring) return;
    final wasActive = _spotActive;
    _measurementRevision++;
    setState(() {
      _measuring = true;
      if (!_spotActive) {
        _measurementRequestedAt = DateTime.now();
        _hr = null;
        _heartRateAt = null;
      }
      _measurementError = null;
    });
    try {
      HapticFeedback.selectionClick();
      if (wasActive) {
        await NativeHealthBridge.stopWearSpotMeasurement();
      } else {
        await NativeHealthBridge.startWearSpotMeasurement();
      }
      if (mounted) setState(() => _spotActive = !wasActive);
    } catch (error) {
      if (mounted) {
        final permission =
            error is PlatformException &&
            error.code.contains('PERMISSION_DENIED');
        setState(
          () => _measurementError = permission
              ? (widget.isUzbek ? 'Ruxsat kerak' : 'Нужен доступ')
              : (widget.isUzbek ? 'Qayta urining' : 'Повторите'),
        );
      }
    } finally {
      _measurementRevision++;
      if (mounted) setState(() => _measuring = false);
      await _refreshHealthStatus();
    }
  }

  int? _hr;
  int? _dailySteps;
  double? _dailyDistance;
  double? _dailyCalories;
  bool _monitoringActive = false;
  String? _monitoringError;
  int? _spo2;
  double? _skinTemp;
  String? _sleepState;
  int _battery = -1;
  List<Map<String, dynamic>> _exerciseTypes = const [];
  List<String> _passiveDataTypes = const [];
  bool _exerciseActive = false;
  String? _activeExerciseType;
  String? _exerciseError;
  int? _exerciseHr;
  _WatchSendState _sendState = _WatchSendState.idle;
  int _sentCount = 0;
  int _sosCountdown = 0;
  _SosOutcome? _sosOutcome;
  // Started with the countdown so the fix is usually ready when it ends.
  Future<SosLocation?>? _sosLocation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshHealthStatus();
    _refreshCapabilities();
    _loadDeviceCredential();
    _startVisualPolling();
    // An SOS saved offline must not wait for someone to press "send".
    _offlineQueueTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _uploadOfflineQueue();
    });
  }

  Future<void> _loadDeviceCredential() async {
    try {
      final token = await DeviceCredentialStore.read();
      if (mounted) setState(() => _deviceToken = token);
      await _uploadOfflineQueue();
    } catch (_) {
      if (mounted) setState(() => _deviceToken = null);
    }
  }

  Future<void> _uploadOfflineQueue() async {
    final token = _deviceToken;
    if (token == null ||
        token.isEmpty ||
        _offlineQueueSyncRunning ||
        _sendState == _WatchSendState.sending) {
      return;
    }
    _offlineQueueSyncRunning = true;
    try {
      final uploaded = await NativeHealthBridge.syncQueuedWearData(
        deviceToken: token,
      );
      if (uploaded > 0 && mounted) setState(() => _sentCount += uploaded);
    } catch (_) {
      // Failed batches stay queued for the next attempt.
    } finally {
      _offlineQueueSyncRunning = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _clockTimer?.cancel();
    _healthStatusTimer?.cancel();
    _sosTimer?.cancel();
    _offlineQueueTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshHealthStatus() async {
    if (!mounted || !_visible) return;
    if (_statusRefreshRunning) {
      _statusRefreshPending = true;
      return;
    }
    _statusRefreshRunning = true;
    final measurementRevision = _measurementRevision;
    try {
      final status = await NativeHealthBridge.getHealthPlatformStatus();
      final exercise = await NativeHealthBridge.getWearExerciseStatus();
      if (!mounted || !_visible) return;
      final pulse = WatchPulse.fromStatus(
        status,
        DateTime.now(),
        notBefore: _measurementRequestedAt,
      );

      final localNow = DateTime.now();
      bool today(DateTime? time) {
        if (time == null || time.isAfter(localNow)) return false;
        final local = time.toLocal();
        return local.year == localNow.year &&
            local.month == localNow.month &&
            local.day == localNow.day;
      }

      double? dailyMetric(String valueKey, String timeKey) {
        final value = status[valueKey];
        return today(DateTime.tryParse('${status[timeKey]}')) &&
                value is num &&
                value.isFinite &&
                value >= 0
            ? value.toDouble()
            : null;
      }

      final distance = dailyMetric(
        'latest_daily_distance_m',
        'latest_daily_distance_at',
      );
      final calories = dailyMetric(
        'latest_daily_calories_kcal',
        'latest_daily_calories_at',
      );
      final stepsAt = DateTime.tryParse('${status['latest_daily_steps_at']}');
      final stepsValue = (status['latest_daily_steps'] as num?)?.toInt();
      final stepsAreFresh =
          today(stepsAt) && stepsValue != null && stepsValue >= 0;

      final spo2Val = (status['latest_spo2_pct'] as num?)?.round();
      final spo2At = DateTime.tryParse('${status['latest_spo2_at']}');
      final spo2IsFresh =
          spo2At != null && DateTime.now().difference(spo2At).inHours <= 24;
      final validSpo2 =
          (spo2IsFresh &&
              spo2Val != null &&
              EdgeSensorFilter.isValidSpo2(spo2Val.toDouble()))
          ? spo2Val
          : null;

      final tempVal = (status['latest_skin_temp_c'] as num?)?.toDouble();
      final tempAt = DateTime.tryParse('${status['latest_skin_temp_at']}');
      final tempIsFresh =
          tempAt != null && DateTime.now().difference(tempAt).inHours <= 24;
      final validTemp =
          (tempIsFresh &&
              tempVal != null &&
              EdgeSensorFilter.isValidSkinTemp(tempVal))
          ? tempVal
          : null;

      final activityState = status['latest_activity_state']?.toString();
      final sleepStage = status['latest_sleep_stage']?.toString();
      final sleepAt = DateTime.tryParse('${status['latest_sleep_at']}');
      final sleepIsFresh =
          sleepAt != null && DateTime.now().difference(sleepAt).inHours <= 24;
      final currentSleepState = (sleepIsFresh || activityState == 'asleep')
          ? (sleepStage ?? activityState)
          : null;

      setState(() {
        _now = DateTime.now();
        _statusUnavailable = false;
        if (measurementRevision == _measurementRevision && !_measuring) {
          _spotActive = status['spot_measurement_active'] == true;
        }
        _activityUpdatedAt = DateTime.tryParse(
          '${status['activity_received_at']}',
        );
        _hr = pulse?.bpm;
        _heartRateAt = pulse?.measuredAt;
        _pulseQualityUnknown = pulse?.qualityUnknown ?? false;
        _sensorPermission = status['heart_rate_permission'] == true;
        _measurementState = '${status['measurement_state'] ?? 'idle'}';
        _metricTimes = {
          Icons.directions_walk_rounded: stepsAt,
          Icons.route_rounded: DateTime.tryParse(
            '${status['latest_daily_distance_at']}',
          ),
          Icons.local_fire_department_outlined: DateTime.tryParse(
            '${status['latest_daily_calories_at']}',
          ),
          Icons.bedtime_rounded: sleepAt,
          Icons.air_rounded: spo2At,
          Icons.thermostat_rounded: tempAt,
        };
        _dailySteps = stepsAreFresh ? stepsValue : null;
        _dailyDistance = distance;
        _dailyCalories = calories;
        _monitoringActive = status['monitoring_registered'] == true;
        _monitoringError = status['monitoring_error']?.toString();
        _spo2 = validSpo2;
        _skinTemp = validTemp;
        _sleepState = currentSleepState;
        _battery = (status['battery_pct'] as num?)?.toInt() ?? -1;
        _exerciseActive = exercise['active'] == true;
        _activeExerciseType = exercise['exercise_type']?.toString();
        _exerciseError = exercise['error']?.toString() ?? _exerciseError;
        final exerciseHr = (exercise['heart_rate_bpm'] as num?)?.round();
        final exerciseHrAt = DateTime.tryParse('${exercise['heart_rate_at']}');
        final exerciseHrIsFresh =
            exerciseHrAt != null &&
            DateTime.now().difference(exerciseHrAt).inMinutes < 2;
        _exerciseHr = exerciseHrIsFresh && exerciseHr != null && exerciseHr > 0
            ? exerciseHr
            : null;
      });
    } catch (_) {
      if (mounted && _visible) setState(() => _statusUnavailable = true);
    } finally {
      _statusRefreshRunning = false;
      if (_statusRefreshPending) {
        _statusRefreshPending = false;
        if (mounted && _visible) unawaited(_refreshHealthStatus());
      }
    }
  }

  Future<void> _startExercise(String type) async {
    if (_exerciseBusy) return;
    setState(() {
      _exerciseBusy = true;
      _exerciseError = null;
    });
    try {
      await NativeHealthBridge.requestWearExercisePermissions();
      await NativeHealthBridge.startWearExercise(exerciseType: type);
      for (var attempt = 0; attempt < 15 && mounted; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await _refreshHealthStatus();
        if (_exerciseActive || _exerciseError != null) break;
      }
      if (mounted && !_exerciseActive && _exerciseError == null) {
        setState(() => _exerciseError = 'not_started');
      }
    } catch (_) {
      if (mounted) setState(() => _exerciseError = 'not_started');
    } finally {
      if (mounted) setState(() => _exerciseBusy = false);
    }
  }

  bool _supportsExercise(String type) => _exerciseTypes.any(
    (exercise) => '${exercise['type']}'.toUpperCase() == type,
  );

  Future<void> _stopExercise() async {
    if (_exerciseBusy) return;
    setState(() {
      _exerciseBusy = true;
      _exerciseError = null;
    });
    try {
      await NativeHealthBridge.stopWearExercise();
      await _refreshHealthStatus();
    } catch (_) {
      if (mounted) setState(() => _exerciseError = 'not_stopped');
    } finally {
      if (mounted) setState(() => _exerciseBusy = false);
    }
  }

  Future<void> _refreshCapabilities() async {
    try {
      final result = await NativeHealthBridge.getWearHealthCapabilities();
      final exerciseTypes = (result['exercise_types'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => item.cast<String, dynamic>())
          .toList();
      final passiveDataTypes =
          (result['passive_data_types'] as List? ?? const [])
              .whereType<String>()
              .toList();
      if (!mounted) return;
      setState(() {
        _exerciseTypes = exerciseTypes;
        _passiveDataTypes = passiveDataTypes;
      });
    } catch (_) {
      // Capability discovery is informative; it must not block watch controls.
    }
  }

  Future<void> _showCapabilities() async {
    if (_sosCountdown > 0) return;
    final uz = widget.isUzbek;
    final types = _passiveDataTypes
        .join(' ')
        .toLowerCase()
        .replaceAll(RegExp('[^a-z]'), '');
    final measurements = <(IconData, String)>[
      if (types.contains('heartrate'))
        (Icons.favorite_rounded, uz ? 'Puls' : 'Пульс'),
      if (types.contains('steps'))
        (Icons.directions_walk_rounded, uz ? 'Qadam' : 'Шаги'),
      if (types.contains('distance'))
        (Icons.route_rounded, uz ? 'Masofa' : 'Расстояние'),
      if (types.contains('calories'))
        (Icons.local_fire_department_rounded, uz ? 'Kaloriya' : 'Калории'),
      if (types.contains('sleep')) (Icons.bedtime_rounded, uz ? 'Uyqu' : 'Сон'),
    ];
    await _showWatchSheet(
      title: uz ? 'Soat holati' : 'Состояние часов',
      closeKey: const ValueKey('close-watch-info'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _watchInfoRow(
            (_deviceToken?.isNotEmpty ?? false)
                ? Icons.link_rounded
                : Icons.link_off_rounded,
            (_deviceToken?.isNotEmpty ?? false)
                ? (uz ? 'Bog‘langan' : 'Привязаны')
                : (uz ? 'Bog‘lanmagan' : 'Не привязаны'),
          ),
          _watchInfoRow(
            _monitoringActive && !_statusUnavailable
                ? Icons.sensors_rounded
                : Icons.sensors_off_rounded,
            _statusUnavailable
                ? (uz ? 'Holat noma’lum' : 'Статус неизвестен')
                : _monitoringError != null
                ? (uz ? 'Qayta yoqing' : 'Повторите')
                : _monitoringActive
                ? (uz ? 'Fon kuzatuvi yoqilgan' : 'Мониторинг включён')
                : (uz ? 'Kuzatuv o‘chiq' : 'Мониторинг выключен'),
          ),
          _watchInfoRow(Icons.update_rounded, _ageLabel(_activityUpdatedAt)),
          const Divider(color: Color(0xFF40516A), height: 24),
          Text(
            uz ? 'O‘lchovlar' : 'Измерения',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          if (measurements.isEmpty)
            _watchInfoRow(
              Icons.hourglass_empty_rounded,
              uz ? 'Kutilmoqda' : 'Ожидание',
            ),
          for (final (icon, label) in measurements) _watchInfoRow(icon, label),
          if (_supportsExercise('WALKING') || _supportsExercise('RUNNING')) ...[
            const Divider(color: Color(0xFF40516A), height: 24),
            if (_supportsExercise('WALKING'))
              _watchInfoRow(
                Icons.directions_walk_rounded,
                uz ? 'Yurish' : 'Ходьба',
              ),
            if (_supportsExercise('RUNNING'))
              _watchInfoRow(
                Icons.directions_run_rounded,
                uz ? 'Yugurish' : 'Бег',
              ),
          ],
        ],
      ),
    );
  }

  Widget _watchInfoRow(IconData icon, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFF88E9DC), size: 23),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );

  Future<void> _syncHealthStreams() async {
    if (_sendState == _WatchSendState.sending) return;
    setState(() => _sendState = _WatchSendState.sending);
    try {
      final platform = await NativeHealthBridge.getHealthPlatformStatus();
      if (platform['wear_os_device'] == true) {
        await NativeHealthBridge.startWearHealthMonitoring();
      } else {
        if (_deviceToken == null || _deviceToken!.isEmpty) {
          throw StateError('Device enrollment is required before health sync.');
        }
        final permissionResult =
            await NativeHealthBridge.requestHealthDataPermissions();
        final canReadHealthData =
            permissionResult['all_granted'] == true ||
            (platform['healthkit_available'] == true &&
                permissionResult['request_completed'] == true);
        if (canReadHealthData) {
          await NativeHealthBridge.syncRecentHealthData(
            deviceToken: _deviceToken!,
            hours: 24,
          );
        }
      }
      if (_battery >= 0 && _deviceToken != null && _deviceToken!.isNotEmpty) {
        try {
          await ApiService.ingestHealthData(
            deviceToken: _deviceToken!,
            batch: HealthDataBatch(
              batchId: NativeHealthBridge.newBatchId(),
              source: HealthDataSource.wearHealthServices,
              samples: [
                HealthSample(
                  metric: 'battery_pct',
                  recordedAt: DateTime.now(),
                  valueNum: _battery.toDouble(),
                  unit: '%',
                  quality: 1.0,
                ),
              ],
            ),
          );
        } catch (_) {}
      }
      final uploaded = _deviceToken == null || _deviceToken!.isEmpty
          ? 0
          : await NativeHealthBridge.syncQueuedWearData(
              deviceToken: _deviceToken!,
            );
      await _refreshHealthStatus();
      if (!mounted) return;
      setState(() {
        _sentCount += uploaded;
        _sendState = _WatchSendState.sent;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sendState = _WatchSendState.failed;
      });
    }
  }

  Future<void> _pairDevice() async {
    if (_pairingBusy || _sosCountdown > 0) return;
    final pair = await Navigator.of(context).push<(String, String)>(
      MaterialPageRoute(
        builder: (_) => _WatchPairingPage(isUzbek: widget.isUzbek),
      ),
    );
    if (pair == null || !mounted) return;

    setState(() => _pairingBusy = true);
    try {
      final token = await ApiService.claimDeviceEnrollment(
        deviceId: pair.$1,
        code: pair.$2,
      );
      await DeviceCredentialStore.save(token);
      // Asked now, not during an emergency, so an SOS can carry a position.
      await NativeHealthBridge.requestLocationPermission();
      if (!mounted) return;
      setState(() {
        _deviceToken = token;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isUzbek ? 'Kod tekshirilsin' : 'Проверьте код'),
        ),
      );
    } finally {
      if (mounted) setState(() => _pairingBusy = false);
    }
  }

  void _startSosCountdown() {
    final configured =
        _patientId.isNotEmpty || (_deviceToken?.isNotEmpty ?? false);
    if (!configured || _sosOutcome == _SosOutcome.sending) return;
    HapticFeedback.mediumImpact();
    if (_sosCountdown > 0) {
      // A second tap during the countdown cancels an accidental press.
      _sosTimer?.cancel();
      _sosLocation = null;
      setState(() {
        _sosCountdown = 0;
        _sosOutcome = null;
      });
      return;
    }
    _sosLocation = NativeHealthBridge.getSosLocation();
    setState(() {
      _sosCountdown = 5;
      _sosOutcome = null;
    });
    _sosTimer?.cancel();
    _sosTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) return;
      if (_sosCountdown <= 1) {
        timer.cancel();
        setState(() => _sosCountdown = 0);
        await _dispatchSos();
        return;
      }
      setState(() => _sosCountdown--);
    });
  }

  Future<void> _dispatchSos() async {
    setState(() => _sosOutcome = _SosOutcome.sending);
    SosLocation? location;
    try {
      // Never hold the SOS for long waiting on a fix.
      location = await (_sosLocation ?? Future<SosLocation?>.value()).timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
    } catch (_) {
      location = null;
    }
    _sosLocation = null;

    bool dispatched = false;
    var refused = false;
    if (_deviceToken != null && _deviceToken!.isNotEmpty) {
      final result = await ApiService.sendDeviceSos(
        deviceToken: _deviceToken!,
        source: 'watch_button',
        latitude: location?.latitude,
        longitude: location?.longitude,
        accuracy: location?.accuracyMeters,
      );
      dispatched = result == DeviceSosResult.accepted;
      refused = result == DeviceSosResult.refused;
    }
    if (!dispatched && _patientId.isNotEmpty) {
      dispatched = await ApiService.triggerSos(
        patientId: _patientId,
        latitude: location?.latitude,
        longitude: location?.longitude,
        accuracyMeters: location?.accuracyMeters,
      );
    }
    var outcome = dispatched
        ? _SosOutcome.sent
        : refused
        ? _SosOutcome.unassigned
        : _SosOutcome.failed;
    // Offline: keep it for the upload queue. A refused SOS would be refused
    // again, so the watch says so instead of claiming it is queued.
    if (!dispatched && !refused) {
      try {
        final emergencyBatch = HealthDataBatch(
          batchId: NativeHealthBridge.newBatchId(),
          source: HealthDataSource.wearHealthServices,
          samples: [
            HealthSample(
              metric: 'fall_detected',
              recordedAt: DateTime.now(),
              valueText: 'manual_sos_trigger',
              quality: 1.0,
              metadata: {'source': 'watch_sos_button', 'offline': true},
            ),
            if (_hr != null)
              HealthSample(
                metric: 'heart_rate_bpm',
                recordedAt: DateTime.now(),
                valueNum: _hr!.toDouble(),
                unit: 'bpm',
              ),
            if (_battery >= 0)
              HealthSample(
                metric: 'battery_pct',
                recordedAt: DateTime.now(),
                valueNum: _battery.toDouble(),
                unit: '%',
              ),
          ],
          metadata: {
            'emergency_sos': true,
            'dispatched_at': DateTime.now().toIso8601String(),
            if (location != null) ...{
              'device_lat': location.latitude,
              'device_lon': location.longitude,
              'device_accuracy_m': ?location.accuracyMeters,
            },
          },
        );
        if (await NativeHealthBridge.enqueueWearDataBatch(emergencyBatch)) {
          outcome = _SosOutcome.queued;
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _sosOutcome = outcome);
  }

  String? _sosOutcomeText(bool uz) => switch (_sosOutcome) {
    null =>
      _sosCountdown > 0
          ? (uz ? 'Bekor qilish uchun bosing' : 'Нажмите для отмены')
          : null,
    _SosOutcome.sending => uz ? 'SOS yuborilmoqda' : 'SOS отправляется',
    _SosOutcome.sent => uz ? 'SOS yuborildi' : 'SOS отправлен',
    _SosOutcome.queued =>
      uz ? 'Aloqa yo‘q: SOS navbatda' : 'Нет связи: SOS в очереди',
    _SosOutcome.unassigned =>
      uz ? 'Soat bemorga biriktirilmagan' : 'Часы не привязаны к пациенту',
    _SosOutcome.failed => uz ? 'SOS yuborilmadi' : 'SOS не отправлен',
  };

  @override
  Widget build(BuildContext context) {
    final uz = widget.isUzbek;
    final enrolled = _deviceToken?.isNotEmpty ?? false;
    final configured = enrolled || _patientId.isNotEmpty;
    final contact =
        _measurementState == 'check_contact' ||
        _measurementState.contains('UNAVAILABLE_DEVICE_OFF_BODY');
    final recent =
        _heartRateAt != null && _now.difference(_heartRateAt!).inSeconds < 60;
    final measuring =
        _measuring ||
        _spotActive ||
        (_hr == null &&
            _measurementState != 'idle' &&
            _measurementState != 'error' &&
            !contact);
    final attention =
        _statusUnavailable ||
        contact ||
        !_sensorPermission ||
        _measurementError != null ||
        _measurementState == 'error';
    final status = _statusUnavailable
        ? (uz ? 'Qayta urining' : 'Повторите')
        : contact
        ? (uz ? 'Soatni taqing' : 'Наденьте часы')
        : !_sensorPermission
        ? (uz ? 'Ruxsat kerak' : 'Нужен доступ')
        : _measurementError != null || _measurementState == 'error'
        ? (uz ? 'Qayta urining' : 'Повторите')
        : _hr != null && _pulseQualityUnknown
        ? (uz ? 'Aniqlik noma’lum' : 'Точность неизвестна')
        : measuring
        ? (uz ? 'Tinch turing' : 'Не двигайтесь')
        : _hr == null
        ? (uz ? 'O‘lchash' : 'Измерить')
        : _pulseQualityUnknown
        ? (uz ? 'Aniqlik noma’lum' : 'Точность неизвестна')
        : recent
        ? ''
        : '${_now.difference(_heartRateAt!).inMinutes} ${uz ? 'daq' : 'мин'}';
    final theme = ThemeData.dark(useMaterial3: true).copyWith(
      scaffoldBackgroundColor: const Color(0xFF080C12),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF63DFCE),
        surface: Color(0xFF151D27),
      ),
    );
    final compact = MediaQuery.sizeOf(context).height <= 240;
    return Theme(
      data: theme,
      child: Scaffold(
        body: Stack(
          children: [
            SingleChildScrollView(
              controller: _scroll,
              key: const ValueKey('watch-scroll'),
              padding: EdgeInsets.fromLTRB(
                28,
                compact ? 19 : 23,
                28,
                _sosCountdown > 0 ? 86 : 42,
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${_now.hour.toString().padLeft(2, '0')}:${_now.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Wmax3DIcon(
                          _battery >= 0 && _battery < 20
                              ? Icons.battery_alert_rounded
                              : Icons.battery_5_bar_rounded,
                          size: 14,
                          color: const Color(0xFFC1CDDC),
                        ),
                        Text(
                          _battery >= 0 ? '$_battery%' : '—',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFC1CDDC),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 13),
                  Semantics(
                    label: uz ? 'Puls' : 'Пульс',
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Wmax3DIcon(
                            Icons.favorite_rounded,
                            size: 29,
                            color: Color(0xFFFF7A89),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            contact || _statusUnavailable
                                ? '—'
                                : _hr?.toString() ?? '—',
                            style: const TextStyle(
                              fontSize: 48,
                              height: 1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'bpm',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFFC1CDDC),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 27,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (measuring)
                          const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Wmax3DIcon(
                            contact
                                ? Icons.watch_rounded
                                : !_sensorPermission
                                ? Icons.lock_outline_rounded
                                : attention
                                ? Icons.refresh_rounded
                                : _hr == null
                                ? Icons.touch_app_rounded
                                : _pulseQualityUnknown
                                ? Icons.help_outline_rounded
                                : recent
                                ? Icons.sensors_rounded
                                : Icons.history_rounded,
                            size: 19,
                            color: attention
                                ? const Color(0xFFFFC080)
                                : const Color(0xFFC1CDDC),
                          ),
                        if (status.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: attention
                                    ? const Color(0xFFFFC080)
                                    : const Color(0xFFE0E8F3),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _iconAction(
                        key: const ValueKey('measure-pulse'),
                        icon: _spotActive
                            ? Icons.stop_rounded
                            : Icons.monitor_heart_outlined,
                        label: _spotActive
                            ? (uz ? 'To‘xtatish' : 'Остановить')
                            : (uz ? 'O‘lchash' : 'Измерить'),
                        onTap: _measuring ? null : _measurePulse,
                        color: const Color(0xFF63DFCE),
                        filled: true,
                      ),
                      const SizedBox(width: 18),
                      Semantics(
                        label: uz
                            ? 'SOS. Besh soniyadan keyin yuboriladi. Qayta bosib bekor qiling.'
                            : 'SOS. Повторное нажатие отменяет.',
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: FilledButton(
                            onPressed: configured ? _startSosCountdown : null,
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: const CircleBorder(),
                              backgroundColor: const Color(0xFF9E2637),
                              foregroundColor: Colors.white,
                            ),
                            child: Text(
                              'SOS',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_sosCountdown == 0 && _sosOutcomeText(uz) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _sosOutcomeText(uz)!,
                        key: const ValueKey('sos-status'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFFFA2AB),
                          fontSize: 10,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Wmax3DIcon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: Color(0xFFBAC8DB),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.update_rounded,
                        size: 13,
                        color: Color(0xFFC1CDDC),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _ageLabel(_activityUpdatedAt),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFFC1CDDC),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          Icons.directions_walk_rounded,
                          _dailySteps?.toString() ?? '—',
                          uz ? 'Qadam' : 'Шаги',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _metricTile(
                          Icons.route_rounded,
                          _dailyDistance == null
                              ? '—'
                              : _dailyDistance! >= 1000
                              ? '${(_dailyDistance! / 1000).toStringAsFixed(1)} km'
                              : '${_dailyDistance!.round()} m',
                          uz ? 'Bugungi masofa' : 'Расстояние сегодня',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          Icons.local_fire_department_outlined,
                          _dailyCalories == null
                              ? '—'
                              : '${_dailyCalories!.round()} kcal',
                          uz
                              ? 'Bugungi jami kaloriya'
                              : 'Всего калорий сегодня',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _metricTile(
                          Icons.bedtime_rounded,
                          _sleepState == null ? '—' : (uz ? 'Uyqu' : 'Сон'),
                          uz ? 'Uyqu' : 'Сон',
                        ),
                      ),
                    ],
                  ),
                  if (_spo2 != null || _skinTemp != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (_spo2 != null)
                          Expanded(
                            child: _metricTile(
                              Icons.air_rounded,
                              '$_spo2%',
                              'SpO₂',
                            ),
                          ),
                        if (_skinTemp != null)
                          Expanded(
                            child: _metricTile(
                              Icons.thermostat_rounded,
                              '${_skinTemp!.toStringAsFixed(1)} °C',
                              uz ? 'Teri harorati' : 'Температура кожи',
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Wmax3DIcon(
                        _monitoringError != null
                            ? Icons.sensors_off_rounded
                            : Icons.sensors_rounded,
                        size: 17,
                        color: const Color(0xFFC1CDDC),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _monitoringError != null
                              ? (uz ? 'Qayta yoqing' : 'Повторите')
                              : _monitoringActive
                              ? (uz ? 'Fon kuzatuvi' : 'Фоновый режим')
                              : (uz ? 'Kuzatuv o‘chiq' : 'Мониторинг выключен'),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFFC1CDDC),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Wmax3DIcon(
                        enrolled ? Icons.link_rounded : Icons.link_off_rounded,
                        size: 20,
                        color: enrolled
                            ? const Color(0xFFC1CDDC)
                            : const Color(0xFFFFC080),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          enrolled
                              ? (uz ? 'Bog‘langan' : 'Привязаны')
                              : (uz ? 'Bog‘lanmagan' : 'Не привязаны'),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFE0E8F3),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _iconAction(
                        key: const ValueKey('pair-watch'),
                        icon: Icons.add_link_rounded,
                        label: uz ? 'Qurilmani bog‘lash' : 'Привязать часы',
                        onTap: _pairingBusy ? null : _pairDevice,
                      ),
                      const SizedBox(width: 14),
                      _iconAction(
                        icon: _sendState == _WatchSendState.failed
                            ? Icons.sync_problem_rounded
                            : Icons.cloud_sync_outlined,
                        label: uz
                            ? 'Fon kuzatuvi va yuborish'
                            : 'Фоновый мониторинг и отправка',
                        onTap: _sendState == _WatchSendState.sending
                            ? null
                            : _syncHealthStreams,
                      ),
                    ],
                  ),
                  if (_pairingBusy || _sendState == _WatchSendState.sending)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  if (_sendState == _WatchSendState.failed)
                    Text(
                      uz ? 'Ulanishni tekshiring' : 'Проверьте связь',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFFFC080),
                      ),
                    ),
                  if (_sentCount > 0)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Wmax3DIcon(
                          Icons.cloud_upload_outlined,
                          size: 14,
                          color: Color(0xFFC1CDDC),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '$_sentCount',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  if (_exerciseTypes.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _iconAction(
                          icon: _exerciseActive
                              ? Icons.stop_rounded
                              : Icons.directions_walk_rounded,
                          label: _exerciseActive
                              ? (uz ? 'Mashqni tugatish' : 'Завершить')
                              : (uz ? 'Yurish' : 'Ходьба'),
                          onTap: _exerciseBusy
                              ? null
                              : _exerciseActive
                              ? _stopExercise
                              : _supportsExercise('WALKING')
                              ? () => _startExercise('WALKING')
                              : null,
                        ),
                        if (_supportsExercise('RUNNING') &&
                            !_exerciseActive) ...[
                          const SizedBox(width: 14),
                          _iconAction(
                            icon: Icons.directions_run_rounded,
                            label: uz ? 'Yugurish' : 'Бег',
                            onTap: _exerciseBusy
                                ? null
                                : () => _startExercise('RUNNING'),
                          ),
                        ],
                      ],
                    ),
                    if (_exerciseBusy)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    if (_exerciseActive)
                      Semantics(
                        label: _activeExerciseType,
                        child: Text(
                          '${_exerciseHr ?? '—'} bpm',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    if (_exerciseError != null)
                      Text(
                        uz ? 'Qayta urining' : 'Повторите',
                        style: const TextStyle(fontSize: 11),
                      ),
                  ],
                  const SizedBox(height: 12),
                  _iconAction(
                    icon: Icons.info_outline_rounded,
                    key: const ValueKey('watch-info'),
                    label: uz ? 'Soat holati' : 'Состояние часов',
                    onTap: _showCapabilities,
                  ),
                  const SizedBox(height: 12),
                  _iconAction(
                    key: const ValueKey('back-to-pulse'),
                    icon: Icons.keyboard_arrow_up_rounded,
                    label: uz ? 'Pulsga qaytish' : 'К пульсу',
                    onTap: _backToPulse,
                  ),
                ],
              ),
            ),
            if (_sosCountdown > 0)
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: SizedBox(
                    width: 132,
                    height: 52,
                    child: FilledButton(
                      key: const ValueKey('cancel-sos'),
                      onPressed: _startSosCountdown,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF9E2637),
                        foregroundColor: Colors.white,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$_sosCountdown',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.close_rounded),
                            const SizedBox(width: 4),
                            Text(
                              uz ? 'Bekor' : 'Отмена',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _iconAction({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    Color color = const Color(0xFFE0E8F3),
    bool filled = false,
  }) => Semantics(
    button: true,
    enabled: onTap != null && _sosCountdown == 0,
    label: label,
    child: Tooltip(
      message: label,
      child: SizedBox(
        width: 52,
        height: 52,
        child: IconButton.filled(
          key: key,
          onPressed: _sosCountdown > 0 ? null : onTap,
          iconSize: 27,
          style: IconButton.styleFrom(
            backgroundColor: filled ? color : const Color(0xFF151D27),
            foregroundColor: filled ? const Color(0xFF080C12) : color,
            disabledBackgroundColor: const Color(0xFF151D27),
            disabledForegroundColor: const Color(0xFF8998AA),
          ),
          icon: Icon(icon),
        ),
      ),
    ),
  );

  Future<void> _showMetric(String label, String value, DateTime? updatedAt) =>
      _showWatchSheet(
        title: label,
        closeKey: const ValueKey('close-metric'),
        child: Column(
          children: [
            FittedBox(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value == '—'
                  ? (widget.isUzbek ? 'Ma’lumot yo‘q' : 'Нет данных')
                  : _ageLabel(updatedAt),
              style: const TextStyle(fontSize: 11, color: Color(0xFFC1CDDC)),
            ),
          ],
        ),
      );

  Future<void> _showWatchSheet({
    required String title,
    required Key closeKey,
    required Widget child,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF151D27),
    builder: (sheetContext) => Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Color(0xFFEAF0F7)),
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .85,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(30, 16, 30, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox.square(
                      dimension: 52,
                      child: IconButton(
                        key: closeKey,
                        tooltip: widget.isUzbek ? 'Yopish' : 'Закрыть',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFFEAF0F7),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                child,
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _metricTile(IconData icon, String value, String label) => Semantics(
    button: true,
    enabled: _sosCountdown == 0,
    excludeSemantics: true,
    label: '$label: $value',
    child: Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: _sosCountdown > 0
            ? null
            : () => _showMetric(label, value, _metricTimes[icon]),
        child: Container(
          constraints: const BoxConstraints(minHeight: 75),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: const Color(0xFF151D27),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF263344)),
          ),
          child: Column(
            children: [
              if (label == 'SpO₂')
                const SizedBox(
                  height: 25,
                  child: Text(
                    'O₂',
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.1,
                      color: Color(0xFFC1CDDC),
                    ),
                  ),
                )
              else
                Wmax3DIcon.tile(
                  icon,
                  size: 25,
                  color: switch (icon) {
                    Icons.directions_walk_rounded => const Color(0xFF278B80),
                    Icons.route_rounded => const Color(0xFF3F77BD),
                    Icons.local_fire_department_outlined => const Color(
                      0xFFB86F35,
                    ),
                    Icons.bedtime_rounded => const Color(0xFF8065B9),
                    _ => const Color(0xFF4F829A),
                  },
                ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Enrollment form sized for a round ~225dp screen with the keyboard open.
class _WatchPairingPage extends StatefulWidget {
  final bool isUzbek;

  const _WatchPairingPage({required this.isUzbek});

  @override
  State<_WatchPairingPage> createState() => _WatchPairingPageState();
}

class _WatchPairingPageState extends State<_WatchPairingPage> {
  final _deviceId = TextEditingController();
  final _code = TextEditingController();
  Timer? _bluetoothPollTimer;
  String? _initialToken;

  @override
  void initState() {
    super.initState();
    DeviceCredentialStore.read().then((token) {
      _initialToken = token;
    });
    // Poll for Bluetooth pairing message received from phone
    _bluetoothPollTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      try {
        final token = await DeviceCredentialStore.read();
        if (token != null &&
            token.isNotEmpty &&
            token != _initialToken &&
            mounted) {
          timer.cancel();
          Navigator.pop(context, ('bluetooth', '000000'));
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _bluetoothPollTimer?.cancel();
    _deviceId.dispose();
    _code.dispose();
    super.dispose();
  }

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    counterText: '',
    filled: true,
    fillColor: const Color(0xFF151D27),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    labelStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFF334155)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFF63DFCE), width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final uz = widget.isUzbek;
    const textStyle = TextStyle(color: Colors.white, fontSize: 12);
    return Scaffold(
      backgroundColor: const Color(0xFF020617),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Text(
              uz ? 'Qurilmani bog‘lash' : 'Привязать устройство',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF38BDF8), width: 1),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.bluetooth_searching_rounded,
                    size: 16,
                    color: Color(0xFF38BDF8),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      uz
                          ? "Telefonda 'Soatni ulash' tugmasini bosing"
                          : "Нажмите 'Подключить часы' на телефоне",
                      style: const TextStyle(
                        color: Color(0xFFE2E8F0),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('watch-pair-device-id'),
              controller: _deviceId,
              textInputAction: TextInputAction.next,
              style: textStyle,
              autocorrect: false,
              decoration: _field(uz ? 'Qurilma ID' : 'ID устройства'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('watch-pair-code'),
              controller: _code,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              style: textStyle,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autocorrect: false,
              decoration: _field(uz ? '6 xonali kod' : 'Код из 6 цифр'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, (
                _deviceId.text.trim(),
                _code.text.trim(),
              )),
              child: Text(uz ? 'Bog‘lash' : 'Привязать'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(uz ? 'Bekor' : 'Отмена'),
            ),
          ],
        ),
      ),
    ),
  );
}
}
