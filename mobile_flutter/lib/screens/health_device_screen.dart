import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/wmax_3d_icon.dart';
import '../widgets/wmax_surface.dart';

import '../api/api_service.dart';
import '../services/device_credential_store.dart';
import '../services/native_health_bridge.dart';
import '../services/session_service.dart';

class HealthDeviceScreen extends StatefulWidget {
  final bool isUzbek;

  const HealthDeviceScreen({super.key, required this.isUzbek});

  @override
  State<HealthDeviceScreen> createState() => _HealthDeviceScreenState();
}

class _HealthDeviceScreenState extends State<HealthDeviceScreen> {
  final _deviceIdController = TextEditingController();
  final _codeController = TextEditingController();
  final _pairFormKey = GlobalKey<FormState>();
  final _deviceIdFocus = FocusNode();
  final _codeFocus = FocusNode();
  bool _credentialLoading = true;

  Map<String, dynamic> _platform = const {};
  String? _deviceToken;
  bool _loading = false;
  bool _pairing = false;
  bool _autoPairing = false;
  bool _showPairForm = true;
  String? _message;
  bool _failed = false;
  Timer? _wearQueueTimer;
  bool _wearQueueSyncRunning = false;

  @override
  void initState() {
    super.initState();
    _loadCredential();
    _refreshPlatform();
    // Watch readings arrive in the native queue in the background; upload
    // them while this screen is open instead of only on a button press.
    _wearQueueTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _uploadWearQueue(),
    );
  }

  Future<void> _uploadWearQueue() async {
    final token = _deviceToken;
    if (token == null || token.isEmpty || _loading || _wearQueueSyncRunning) {
      return;
    }
    _wearQueueSyncRunning = true;
    try {
      await NativeHealthBridge.syncQueuedWearData(deviceToken: token);
    } catch (_) {
      // Failed batches stay in the native queue for the next attempt.
    } finally {
      _wearQueueSyncRunning = false;
    }
  }

  @override
  void dispose() {
    _wearQueueTimer?.cancel();
    _deviceIdController.dispose();
    _codeController.dispose();
    _deviceIdFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _loadCredential() async {
    try {
      final token = await DeviceCredentialStore.read();
      if (mounted) {
        setState(() {
          _credentialLoading = false;
          _deviceToken = token;
          _showPairForm = token == null || token.isEmpty;
        });
        await _uploadWearQueue();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _credentialLoading = false;
          _deviceToken = null;
          _showPairForm = true;
          _failed = true;
          _message = widget.isUzbek
              ? 'Saqlangan qurilma kalitini ochib bo‘lmadi. Qayta bog‘lang.'
              : 'Не удалось открыть сохранённый ключ. Привяжите устройство заново.';
        });
      }
    }
  }

  Future<void> _refreshPlatform() async {
    try {
      final platform = await NativeHealthBridge.getHealthPlatformStatus();
      if (mounted) setState(() => _platform = platform);
    } catch (_) {
      if (mounted) setState(() => _platform = const {});
    }
  }

  Future<void> _sync() async {
    final token = _deviceToken;
    if (token == null || token.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final platform = await NativeHealthBridge.getHealthPlatformStatus();
      if (mounted) setState(() => _platform = platform);
      final permission =
          await NativeHealthBridge.requestHealthDataPermissions();
      // Sync whatever the person allowed; declined record types are skipped
      // by the native reader instead of blocking every other type.
      final granted =
          permission['all_granted'] == true ||
          (permission['granted'] is List &&
              (permission['granted'] as List).isNotEmpty) ||
          (platform['healthkit_available'] == true &&
              permission['request_completed'] == true);
      if (!granted) {
        throw StateError('Health data access was not granted.');
      }
      final receipt = await NativeHealthBridge.syncRecentHealthData(
        deviceToken: token,
        hours: 24,
      );
      final queued = await NativeHealthBridge.syncQueuedWearData(
        deviceToken: token,
      );
      if (mounted) {
        setState(() {
          final accepted = receipt['accepted'] ?? 0;
          final duplicates = receipt['duplicate'] ?? 0;
          final rejected = receipt['rejected'] ?? 0;
          final readCount =
              (receipt['read_samples'] ?? 0) +
              (receipt['read_sleep_sessions'] ?? 0) +
              (receipt['read_exercise_sessions'] ?? 0);
          final deniedTypes = receipt['denied_record_types'];
          final deniedLabel = deniedTypes is List && deniedTypes.isNotEmpty
              ? ' Ruxsat yo‘q: ${deniedTypes.join(', ')}.'
              : '';
          _message = widget.isUzbek
              ? 'Health Connect o‘qidi: $readCount. Server qabul qildi: $accepted; takroriy: $duplicates; rad etdi: $rejected. Soat navbatidan: $queued.$deniedLabel'
              : 'Health Connect прочитал: $readCount. Сервер принял: $accepted; дубликаты: $duplicates; отклонено: $rejected. Из очереди часов: $queued.$deniedLabel';
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = widget.isUzbek
              ? 'Sinxronlash bajarilmadi. Ruxsat va internetni tekshiring.'
              : 'Не удалось синхронизировать. Проверьте доступ и интернет.';
          _failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pairDevice() async {
    if (_pairing || _loading) return;
    if (!_pairFormKey.currentState!.validate()) {
      if (_deviceIdController.text.trim().isEmpty) {
        _deviceIdFocus.requestFocus();
      } else {
        _codeFocus.requestFocus();
      }
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pairing = true;
      _message = null;
    });
    try {
      final token = await ApiService.claimDeviceEnrollment(
        deviceId: _deviceIdController.text.trim(),
        code: _codeController.text.trim(),
      );
      await DeviceCredentialStore.save(token);
      if (mounted) {
        setState(() {
          _deviceToken = token;
          _showPairForm = false;
          _codeController.clear();
          _failed = false;
          _message = widget.isUzbek
              ? 'Qurilma muvaffaqiyatli bog‘landi.'
              : 'Устройство успешно привязано.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _message = widget.isUzbek
              ? 'Bog‘lash bajarilmadi. Qurilma ID va bir martalik kodni tekshiring.'
              : 'Не удалось привязать. Проверьте ID устройства и одноразовый код.';
        });
      }
    } finally {
      if (mounted) setState(() => _pairing = false);
    }
  }

  Future<void> _autoPairWatch() async {
    if (_autoPairing || _loading || _pairing) return;
    setState(() {
      _autoPairing = true;
      _message = null;
    });
    final uz = widget.isUzbek;
    try {
      final patientId = await SessionService.getSelectedPatientId();
      if (patientId == null || patientId.isEmpty) {
        throw StateError(
          uz
              ? 'Bemor hisobi topilmadi. Avval hisobga kiring.'
              : 'Аккаунт пациента не найден. Сначала войдите в систему.',
        );
      }
      final pairData = await ApiService.autoPairPatientDevice(
        patientId: patientId,
      );
      final token = pairData['device_token'] as String;
      final model = pairData['model'] as String? ?? 'Galaxy Watch';
      final patientName =
          await SessionService.getActivePatientName() ?? 'Bemor';
      final baseUrl = await SessionService.getBaseUrl();

      await DeviceCredentialStore.save(token);
      int watchCount = 0;
      try {
        watchCount = await NativeHealthBridge.sendDeviceCredentialToWatch(
          token: token,
          patientId: patientId,
          patientName: patientName,
          baseUrl: baseUrl,
        );
      } catch (err) {
        debugPrint('Bluetooth watch credential send error: $err');
      }

      if (mounted) {
        setState(() {
          _deviceToken = token;
          _showPairForm = false;
          _failed = false;
          _message = watchCount > 0
              ? (uz
                    ? '✅ $model va telefon Bluetooth orqali muvaffaqiyatli bog‘landi!'
                    : '✅ $model и телефон успешно сопряжены по Bluetooth!')
              : (uz
                    ? '✅ Telefon bog‘landi! Soat bilan Bluetooth sinxronlash faollashtirildi.'
                    : '✅ Телефон привязан! Активирована Bluetooth-синхронизация с часами.');
        });
      }
      await _uploadWearQueue();
    } catch (e) {
      if (mounted) {
        setState(() {
          _failed = true;
          _message = uz
              ? 'Avtomatik bog‘lashda xatolik: ${e.toString().replaceAll('Exception:', '').trim()}'
              : 'Ошибка автопривязки: ${e.toString().replaceAll('Exception:', '').trim()}';
        });
      }
    } finally {
      if (mounted) setState(() => _autoPairing = false);
    }
  }

  InputDecoration _fieldDecoration(
    String label,
    IconData icon,
  ) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: Colors.white,
    prefixIcon: Padding(
      padding: const EdgeInsets.all(12),
      child: Wmax3DIcon.tile(icon, color: const Color(0xFF5B80E7), size: 27),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFFDCE5F2)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFF2864EE), width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final uz = widget.isUzbek;
    final paired = _deviceToken?.isNotEmpty ?? false;
    final isAvailable =
        _platform['healthkit_available'] == true ||
        _platform['health_connect_available'] == true;
    final provider = _platform['health_platform'] == 'healthkit'
        ? 'Apple Health'
        : 'Health Connect';

    return Scaffold(
      backgroundColor: WmaxSurface.background,
      appBar: AppBar(
        backgroundColor: WmaxSurface.background,
        scrolledUnderElevation: 0,
        title: Text(
          uz ? 'Bu telefon' : 'Этот телефон',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: _credentialLoading
          ? Center(
              child: CircularProgressIndicator(
                semanticsLabel: uz
                    ? 'Telefon holati yuklanmoqda'
                    : 'Загрузка состояния телефона',
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Wmax3DIcon.tile(
                          !paired
                              ? Icons.phonelink_setup_rounded
                              : Icons.phonelink_ring_rounded,
                          size: 64,
                          color: !paired
                              ? WmaxSurface.blue
                              : const Color(0xFF16A34A),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _showPairForm
                            ? (uz ? 'Telefonni ulash' : 'Привязка телефона')
                            : (uz ? 'Telefon bog‘langan' : 'Телефон привязан'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _showPairForm
                            ? (uz
                                  ? 'Bu telefondan ma’lumot yuborish uchun klinika bergan qurilma ID va kodni kiriting.'
                                  : 'Введите ID устройства и код от клиники, чтобы отправлять данные с этого телефона.')
                            : (uz
                                  ? 'Ma’lumotlar klinika bergan qurilma hisobiga yuboriladi.'
                                  : 'Данные отправляются в учётную запись устройства, выданного клиникой.'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: WmaxSurface.decoration(radius: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wmax3DIcon(
                              Icons.health_and_safety_outlined,
                              size: 22,
                              color: WmaxSurface.muted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isAvailable
                                    ? (uz
                                          ? '$provider · berilgan ruxsatlar doirasida sinxronlanadi'
                                          : '$provider · синхронизация в рамках выданных разрешений')
                                    : (uz
                                          ? '$provider bu telefonda mavjud emas'
                                          : '$provider недоступен на этом телефоне'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: WmaxSurface.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_showPairForm || _deviceToken == null) ...[
                        FilledButton.icon(
                          key: const ValueKey('auto-pair-device-submit'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: !_autoPairing && !_pairing
                              ? _autoPairWatch
                              : null,
                          icon: _autoPairing
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.bluetooth_connected_rounded,
                                  size: 22,
                                ),
                          label: Text(
                            _autoPairing
                                ? (uz ? "Bog'lanmoqda..." : "Подключение...")
                                : (uz
                                      ? 'Soatni bir tegishda ulash (Bluetooth)'
                                      : 'Подключить часы в 1 клик (Bluetooth)'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                uz ? 'yoki qo‘lda kiritish' : 'или вручную',
                                style: const TextStyle(
                                  color: WmaxSurface.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Form(
                          key: _pairFormKey,
                          child: Column(
                            children: [
                              TextFormField(
                                focusNode: _deviceIdFocus,
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? (uz
                                          ? 'Qurilma ID ni kiriting'
                                          : 'Введите ID устройства')
                                    : null,
                                controller: _deviceIdController,
                                autocorrect: false,
                                textInputAction: TextInputAction.next,
                                enabled: !_pairing,
                                decoration: _fieldDecoration(
                                  uz ? 'Qurilma ID' : 'ID устройства',
                                  Icons.watch_rounded,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                focusNode: _codeFocus,
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? (uz ? 'Kodni kiriting' : 'Введите код')
                                    : null,
                                controller: _codeController,
                                keyboardType: TextInputType.number,
                                maxLength: 6,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) =>
                                    FocusScope.of(context).unfocus(),
                                autocorrect: false,
                                enabled: !_pairing,
                                decoration: _fieldDecoration(
                                  uz ? 'Bir martalik kod' : 'Одноразовый код',
                                  Icons.key_rounded,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('phone-enroll-submit'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2864EE),
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: !_pairing ? _pairDevice : null,
                          icon: _pairing
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Wmax3DIcon(Icons.link),
                          label: Text(
                            uz ? 'Telefonni ulash' : 'Привязать телефон',
                          ),
                        ),
                        if (paired)
                          TextButton(
                            key: const ValueKey('cancel-phone-rebind'),
                            onPressed: _pairing
                                ? null
                                : () {
                                    FocusScope.of(context).unfocus();
                                    setState(() {
                                      _showPairForm = false;
                                      _message = null;
                                      _codeController.clear();
                                    });
                                  },
                            child: Text(uz ? 'Bekor qilish' : 'Отмена'),
                          ),
                      ] else ...[
                        FilledButton.icon(
                          key: const ValueKey('phone-sync-submit'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2864EE),
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: isAvailable && !_loading ? _sync : null,
                          icon: _loading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Wmax3DIcon(Icons.sync),
                          label: Text(uz ? 'Sinxronlash' : 'Синхронизировать'),
                        ),
                        TextButton(
                          key: const ValueKey('phone-rebind'),
                          onPressed: _loading
                              ? null
                              : () => setState(() {
                                  _showPairForm = true;
                                  _message = null;
                                }),
                          child: Text(
                            uz
                                ? 'Telefonni qayta ulash'
                                : 'Перепривязать телефон',
                          ),
                        ),
                      ],
                      if (_message case final message?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: WmaxSurface.decoration(
                              tint: _failed
                                  ? Theme.of(context).colorScheme.error
                                  : const Color(0xFF166534),
                              radius: 16,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wmax3DIcon(
                                  _failed
                                      ? Icons.info_outline_rounded
                                      : Icons.check_circle_rounded,
                                  size: 21,
                                  color: _failed
                                      ? Theme.of(context).colorScheme.error
                                      : const Color(0xFF166534),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    message,
                                    style: TextStyle(
                                      height: 1.4,
                                      color: _failed
                                          ? Theme.of(context).colorScheme.error
                                          : const Color(0xFF166534),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
