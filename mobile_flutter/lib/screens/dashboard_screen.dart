import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/liquid_glass.dart';
import '../widgets/wmax_3d_icon.dart';
import '../widgets/wmax_surface.dart';
import '../models/models.dart';
import '../services/session_service.dart';
import '../api/api_service.dart';
import '../widgets/vitals_card.dart';
import 'health_screen.dart';
import 'health_device_screen.dart';
import 'medical_record_screen.dart';
import 'patient_assistant_screen.dart';
import 'account_permissions_screen.dart';
import 'subscription_screen.dart';
import 'survey_screen.dart';
import '../widgets/language_selector.dart';
import '../services/health_auto_sync.dart';
import '../services/native_health_bridge.dart';
import '../services/device_credential_store.dart';
import '../services/realtime_service.dart';
import '../utils/launcher_utils.dart';

typedef PatientViewLoader =
    Future<RelativePatientView> Function({
      required String patientAccessToken,
      required String patientId,
      required String patientName,
    });

class CaregiverMainDashboard extends StatefulWidget {
  final bool isUzbek;
  final List<PatientSummary> initialPatients;
  final VoidCallback onToggleLang;
  final ValueChanged<bool>? onSelectLang;
  final VoidCallback onLogout;
  final PatientViewLoader? patientViewLoader;

  const CaregiverMainDashboard({
    super.key,
    required this.isUzbek,
    required this.initialPatients,
    required this.onToggleLang,
    this.onSelectLang,
    required this.onLogout,
    this.patientViewLoader,
  });

  @override
  State<CaregiverMainDashboard> createState() => _CaregiverMainDashboardState();
}

class _CaregiverMainDashboardState extends State<CaregiverMainDashboard> {
  String? _wearDeviceToken;
  int? _connectedWatchNodeCount;
  int _currentTabIndex = 0;
  late List<PatientSummary> _patients;
  int _selectedPatientIndex = 0;

  RelativePatientView? _currentPatientView;
  bool _isLoadingView = false;
  int _viewRequestRevision = 0;

  // Local alert notifications
  final Map<String, List<Map<String, dynamic>>> _patientAlerts = {};
  List<Map<String, dynamic>> _alertsFor(String patientId) =>
      _patientAlerts.putIfAbsent(patientId, () => []);
  List<Map<String, dynamic>> get _alerts =>
      _patients.isEmpty ? const [] : _alertsFor(currentPatient.id);

  List<Map<String, dynamic>> _pendingSurveys = [];

  Timer? _autoRefreshTimer;
  StreamSubscription<RealtimeEvent>? _realtimeSub;
  bool _wearQueueSyncRunning = false;
  bool _isAutoPairing = false;

  @override
  void initState() {
    super.initState();
    _patients = widget.initialPatients;

    _initActivePatient();
    _fetchCurrentPatientData();
    _fetchPendingSurveys();
    _refreshServerAlerts();
    _loadWearDeviceCredential();
    _refreshWatchConnection();
    _syncWearQueue();
    _initRealtimeSubscription();

    // Fallback heartbeat sync every 45 seconds (WebSocket handles instantaneous updates)
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 45), (timer) {
      if (mounted) {
        _fetchCurrentPatientData(silent: true);
        _fetchPendingSurveys();
        _refreshServerAlerts();
        _syncWearQueue();
        _refreshWatchConnection();
      }
    });
  }

  Future<void> _fetchPendingSurveys() async {
    try {
      final list = await ApiService.fetchPendingSurveys();
      if (!mounted) return;
      setState(() => _pendingSurveys = list);
    } catch (_) {}
  }

  Future<void> _refreshServerAlerts() async {
    if (_patients.isEmpty) return;
    try {
      final serverAlerts =
          await ApiService.fetchPatientAlerts(patientId: currentPatient.id);
      if (!mounted) return;
      setState(() {
        final currentAlerts = _alertsFor(currentPatient.id);
        for (final item in serverAlerts) {
          final id = item['id']?.toString() ?? '';
          if (id.isEmpty) continue;
          final exists = currentAlerts.any((a) => a['id'] == id);
          if (!exists) {
            final isCrit =
                item['level'] == 'red' || item['is_critical'] == true;
            final title = item['title']?.toString() ??
                (isCrit
                    ? (widget.isUzbek ? 'Kritik signal' : 'Критический сигнал')
                    : (widget.isUzbek
                        ? 'Klinik xabar'
                        : 'Клиническое оповещение'));
            final details = item['details']?.toString() ??
                item['description']?.toString() ??
                '';
            final timeStr = item['created_at']?.toString() ?? '';
            currentAlerts.insert(0, {
              'id': id,
              'titleUz': title,
              'titleRu': title,
              'descUz': details,
              'descRu': details,
              'time': timeStr.length > 16
                  ? timeStr.substring(0, 16).replaceFirst('T', ' ')
                  : timeStr,
              'isCritical': isCrit,
            });
          }
        }
      });
    } catch (_) {}
  }

  void _initRealtimeSubscription() {
    RealtimeService.instance.connect();
    _realtimeSub?.cancel();
    _realtimeSub = RealtimeService.instance.events.listen((event) {
      if (!mounted) return;
      final pid = event.patientId;
      if (pid == null ||
          _patients.any((p) => p.id.toLowerCase() == pid.toLowerCase())) {
        _fetchCurrentPatientData(silent: true);
      }
    });
  }

  Future<void> _initActivePatient() async {
    final activeId = await SessionService.getActivePatientId();
    if (activeId != null && _patients.isNotEmpty) {
      final index = _patients.indexWhere((p) => p.id == activeId);
      if (index >= 0 && index != _selectedPatientIndex) {
        if (mounted) {
          setState(() {
            _selectedPatientIndex = index;
            _currentPatientView = null;
            _isLoadingView = true;
            _viewRequestRevision++;
          });
          _fetchCurrentPatientData();
        }
      }
    }
  }

  Future<void> _loadWearDeviceCredential() async {
    try {
      final token = await DeviceCredentialStore.read();
      if (!mounted) return;
      setState(() => _wearDeviceToken = token);
      await _syncWearQueue();
    } catch (_) {
      // The caregiver dashboard remains available if secure storage fails.
    }
  }

  Future<void> _refreshWatchConnection() async {
    try {
      final nodes = await NativeHealthBridge.getConnectedWatchNodes();
      if (!mounted) return;
      setState(() => _connectedWatchNodeCount = nodes.length);
    } catch (_) {
      if (!mounted) return;
      setState(() => _connectedWatchNodeCount = null);
    }
  }

  Future<void> _syncWearQueue() async {
    final token = _wearDeviceToken;
    if (_wearQueueSyncRunning) return;
    if (token == null || token.isEmpty) {
      if (!_isAutoPairing && _patients.isNotEmpty) {
        _autoPairWatch();
      }
      return;
    }
    _wearQueueSyncRunning = true;
    try {
      final platform = await NativeHealthBridge.getHealthPlatformStatus();
      if (platform['wear_os_device'] != true) {
        await NativeHealthBridge.syncQueuedWearData(deviceToken: token);
      }
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('401') ||
          errStr.contains('yaroqsiz') ||
          errStr.contains('unauthorized')) {
        debugPrint('Device token rejected (401), auto re-pairing...');
        _autoPairWatch();
      }
    } finally {
      _wearQueueSyncRunning = false;
    }
    // SpO2, HRV, sleep stages and skin temperature from Samsung Health and
    // other watch apps reach the phone through Health Connect.
    await HealthAutoSync.syncIfDue(deviceToken: token);
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _realtimeSub?.cancel();
    super.dispose();
  }

  // Only read when _patients is non-empty; build() shows an empty state first.
  PatientSummary get currentPatient =>
      _patients[_selectedPatientIndex.clamp(0, _patients.length - 1)];

  Future<void> _fetchCurrentPatientData({bool silent = false}) async {
    if (_patients.isEmpty) return;

    if (!silent) {
      setState(() => _isLoadingView = true);
    }

    final p = currentPatient;
    final revision = ++_viewRequestRevision;
    bool isCurrentRequest() =>
        mounted &&
        currentPatient.id == p.id &&
        revision == _viewRequestRevision;
    try {
      final loader = widget.patientViewLoader ?? ApiService.fetchPatientView;
      final view = await loader(
        patientAccessToken: p.accessToken,
        patientId: p.id,
        patientName: p.fullName,
      );

      if (isCurrentRequest()) {
        setState(() {
          _currentPatientView = view;
          _isLoadingView = false;
          // Synchronize alerts from live backend
          for (final a in view.alerts) {
            final exists = _alerts.any((item) => item['id'] == a.id);
            if (!exists) {
              _alerts.insert(0, {
                'id': a.id,
                'titleUz': a.level == AlertLevel.red
                    ? '🚨 Kritik Signal (Z-Score: ${a.compositeScore.toStringAsFixed(1)})'
                    : '⚠️ Klinik Ogohlantirish',
                'titleRu': a.level == AlertLevel.red
                    ? '🚨 Критический сигнал (Z-Score: ${a.compositeScore.toStringAsFixed(1)})'
                    : '⚠️ Предупреждение',
                'descUz': '${p.fullName} bo\'yicha signal: ${a.reason}',
                'descRu': 'Сигнал по ${p.fullName}: ${a.reason}',
                'time':
                    '${a.ts.hour.toString().padLeft(2, '0')}:${a.ts.minute.toString().padLeft(2, '0')}',
                'isCritical': a.level == AlertLevel.red,
              });
            }
          }
        });
      }
    } on SessionExpiredException {
      if (isCurrentRequest()) _onSessionExpired();
    } catch (_) {
      if (isCurrentRequest() && !silent) {
        setState(() {
          _currentPatientView = ApiService.generateFallbackView(
            p.id,
            p.fullName,
          );
          _isLoadingView = false;
        });
      }
    }
  }

  bool _sessionExpiredShown = false;

  void _onSessionExpired() {
    if (!mounted || _sessionExpiredShown) return;
    _sessionExpiredShown = true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.isUzbek
              ? "Sessiya muddati tugadi. Iltimos, qayta kiring."
              : "Сессия истекла. Пожалуйста, войдите снова.",
        ),
      ),
    );
    widget.onLogout();
  }

  Future<void> _onSelectPatient(int index) async {
    if (_selectedPatientIndex == index) return;
    HapticFeedback.selectionClick();
    final p = _patients[index];
    setState(() {
      _selectedPatientIndex = index;
      _currentPatientView = null;
      _isLoadingView = true;
      _viewRequestRevision++;
    });
    await SessionService.switchPatient(p);
    if (mounted && currentPatient.id == p.id) _fetchCurrentPatientData();
  }

  void _triggerSos() async {
    final p = currentPatient;
    final success = await ApiService.triggerSos(patientId: p.id);
    if (!mounted) return;

    if (success) {
      setState(() {
        _alertsFor(p.id).insert(0, {
          "titleUz": "🚨 Shoshilinch SOS chaqiruvi!",
          "titleRu": "🚨 Экстренный SOS вызов!",
          "descUz":
              "${p.fullName} uchun SOS saqlandi; oila va mas'ul klinika xodimlariga xabar yuboriladi. 103 avtomatik chaqirilmaydi.",
          "descRu":
              "SOS для ${p.fullName} сохранён; семья и ответственный персонал клиники будут уведомлены. 103 автоматически не вызывается.",
          "time": "Hozirgina",
          "isCritical": true,
        });
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.isUzbek
                  ? "${p.fullName}: 🚨 SOS qabul qilindi. Xabar yuborilmoqda — zarur bo'lsa 103 ga o'zingiz qo'ng'iroq qiling."
                  : "${p.fullName}: 🚨 SOS принят. Уведомления отправляются — при необходимости позвоните в 103 сами.",
            ),
            backgroundColor: const Color(0xFFDC2626),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } else {
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              widget.isUzbek ? "⚠️ Aloqa xatosi!" : "⚠️ Ошибка связи!",
            ),
            content: Text(
              widget.isUzbek
                  ? "Server bilan aloqa uzildi! SOS signali yetib bormasligi mumkin. Iltimos, darhol 103 ga to'g'ridan-to'g'ri telefon qiling!"
                  : "Связь с сервером прервана! Сигнал SOS может не дойти. Пожалуйста, немедленно позвоните в 103 напрямую!",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(widget.isUzbek ? "Yopish" : "Закрыть"),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  makePhoneCall("103");
                },
                icon: const Wmax3DIcon(Icons.phone),
                label: Text(
                  widget.isUzbek ? "103 ga qo'ng'iroq" : "Позвонить в 103",
                ),
              ),
            ],
          ),
        );
      }
    }
  }

  void _showEmergencyCountdownDialog(bool uz) {
    HapticFeedback.heavyImpact();
    int countdown = 5;
    Timer? timer;
    bool dispatched = false;

    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
              if (countdown <= 1) {
                t.cancel();
                if (!dispatched) {
                  dispatched = true;
                  Navigator.of(sheetContext).pop();
                  _triggerSos();
                }
              } else {
                setModalState(() {
                  countdown--;
                });
                HapticFeedback.lightImpact();
              }
            });

            return Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.45),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                    blurRadius: 32,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 4.5,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFDC2626),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              uz
                                  ? "🚨 Shoshilinch SOS chaqiruvi"
                                  : "🚨 Экстренный SOS вызов",
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              uz
                                  ? "${currentPatient.fullName} uchun xabar yuboriladi"
                                  : "Будет отправлен сигнал для ${currentPatient.fullName}",
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFFEF4444,
                          ).withValues(alpha: 0.45),
                          blurRadius: 20,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        '$countdown',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    uz
                        ? "Oila va shifokorga xabar ketmoqda ($countdown s)..."
                        : "Уведомление семье и врачу через ($countdown с)...",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            timer?.cancel();
                            Navigator.of(sheetContext).pop();
                            makePhoneCall('103');
                          },
                          icon: const Icon(
                            Icons.phone_in_talk_rounded,
                            size: 18,
                            color: Color(0xFF059669),
                          ),
                          label: Text(
                            uz ? "103 Tez Yordam" : "103 Скорая",
                            style: const TextStyle(
                              color: Color(0xFF059669),
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: const BorderSide(
                              color: Color(0xFF10B981),
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            timer?.cancel();
                            Navigator.of(sheetContext).pop();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF1F5F9),
                            foregroundColor: const Color(0xFF475569),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(
                            uz ? "Bekor qilish" : "Отмена",
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () {
                      timer?.cancel();
                      if (!dispatched) {
                        dispatched = true;
                        Navigator.of(sheetContext).pop();
                        _triggerSos();
                      }
                    },
                    icon: const Icon(
                      Icons.bolt_rounded,
                      size: 16,
                      color: Color(0xFFDC2626),
                    ),
                    label: Text(
                      uz
                          ? "Kutmasdan hoziroq yuborish"
                          : "Отправить немедленно",
                      style: const TextStyle(
                        color: Color(0xFFDC2626),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      timer?.cancel();
    });
  }

  void _openAlertsSheet(bool uz) {
    HapticFeedback.lightImpact();
    _refreshServerAlerts();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x29000000),
                blurRadius: 30,
                offset: Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: Color(0xFF2563EB),
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        uz
                            ? "Bildirishnomalar va xabarlar"
                            : "Уведомления и сигналы",
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              Expanded(child: _buildAlertsView(uz)),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool uz = widget.isUzbek;

    Widget emptyPatientState() => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          uz
              ? "Sizga hali bemor biriktirilmagan. Shifokoringizdan taklif so'rang."
              : "К вам ещё не привязан пациент. Попросите врача отправить приглашение.",
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            height: 1.5,
            color: WmaxSurface.muted,
          ),
        ),
      ),
    );
    final pages = [
      _patients.isEmpty ? emptyPatientState() : _buildMonitoringView(uz),
      _patients.isEmpty
          ? emptyPatientState()
          : HealthScreen(
              isUzbek: uz,
              patient: currentPatient,
              active: _currentTabIndex == 1,
            ),
      _patients.isEmpty
          ? emptyPatientState()
          : Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : 100,
              ),
              child: PatientAssistantScreen(
                patient: currentPatient,
                isUzbek: uz,
                embedded: true,
              ),
            ),
      _buildProfileView(uz),
    ];

    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final bool isTesting =
        !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    return LiquidAmbientBackground(
      animated: !reduceMotion && !isTesting,
      isDark: false,
      child: Scaffold(
        extendBody: true,
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.white.withValues(alpha: 0.78),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          titleSpacing: 16,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Wmax3DIcon.tile(
                  Icons.favorite_rounded,
                  color: Color(0xFF3B82F6),
                  size: 26,
                ),
                const SizedBox(width: 8),
                Text(
                  (uz
                      ? ['Monitoring', 'Salomatlik', 'AI', 'Hisob']
                      : [
                          'Обзор',
                          'Здоровье',
                          'AI',
                          'Аккаунт',
                        ])[_currentTabIndex],
                  style: TextStyle(
                    color: Color(0xFF0F172A),
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (_patients.isNotEmpty && _currentTabIndex != 3) ...[
              _buildLiveRealtimeBadge(uz),
              const SizedBox(width: 4),
              IconButton(
                key: const ValueKey('appbar-alerts'),
                tooltip: uz ? 'Xabarlar' : 'Уведомления',
                onPressed: () => _openAlertsSheet(uz),
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Wmax3DIcon.tile(
                      Icons.notifications_rounded,
                      color: Color(0xFFF59E0B),
                      size: 28,
                    ),
                    if (_alerts.isNotEmpty)
                      Positioned(
                        top: -2,
                        right: -3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x66EF4444),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 14,
                            minHeight: 14,
                          ),
                          child: Text(
                            _alerts.length > 9 ? '9+' : '${_alerts.length}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 12),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Column(
                children: [
                  if (_currentTabIndex != 3) _buildPatientSwitcher(uz),
                  Expanded(
                    child: IndexedStack(
                      index: _currentTabIndex,
                      children: pages,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar:
            _currentTabIndex == 2 && MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : SafeArea(top: false, bottom: true, child: _buildCurvedNavBar(uz)),
      ),
    );
  }

  Widget _buildPatientSwitcher(bool uz) {
    if (_patients.isEmpty) return const SizedBox.shrink();
    final p = currentPatient;
    final relText = p.isSelf ? (uz ? "O'zim" : "Я") : p.relationship;

    final Color statusDotColor = switch (p.level) {
      AlertLevel.red => const Color(0xFFEF4444),
      AlertLevel.amber => const Color(0xFFF59E0B),
      AlertLevel.green => const Color(0xFF10B981),
      _ => const Color(0xFF94A3B8),
    };

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const ValueKey('persona-pill'),
                onTap: () => _openProfileSwitcherModal(uz),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.90),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                      BoxShadow(
                        color: statusDotColor.withValues(alpha: 0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _buildAvatarIcon(p, size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    p.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: WmaxSurface.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: statusDotColor,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: statusDotColor.withValues(
                                          alpha: 0.6,
                                        ),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              relText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: p.isSelf
                                    ? WmaxSurface.blue
                                    : WmaxSurface.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF0F172A,
                          ).withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Thumb-reachable Quick SOS Glass Pill
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('patient-sos'),
              onTap: () => _showEmergencyCountdownDialog(uz),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEF4444), Color(0xFFBE123C)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.40),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(
                      Icons.emergency_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarIcon(PatientSummary p, {double size = 38}) {
    final relLower = p.relationship.toLowerCase();
    final bool isElder =
        relLower.contains('ota') ||
        relLower.contains('ona') ||
        relLower.contains('buva') ||
        relLower.contains('bobo') ||
        relLower.contains('otam') ||
        relLower.contains('onam') ||
        relLower.contains('пожилой') ||
        relLower.contains('отец') ||
        relLower.contains('мать') ||
        relLower.contains('дедушка') ||
        relLower.contains('бабушка') ||
        p.age >= 65;

    final IconData iconData;
    final List<Color> gradientColors;
    final Color shadowColor;

    if (p.isSelf) {
      iconData = Icons.person_rounded;
      gradientColors = const [Color(0xFF38BDF8), Color(0xFF0284C7)];
      shadowColor = const Color(0xFF0284C7);
    } else if (isElder) {
      iconData = Icons.elderly_rounded;
      gradientColors = const [Color(0xFFFB923C), Color(0xFFEA580C)];
      shadowColor = const Color(0xFFEA580C);
    } else {
      iconData = Icons.favorite_rounded;
      gradientColors = const [Color(0xFFF472B6), Color(0xFFDB2777)];
      shadowColor = const Color(0xFFDB2777);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.7),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withValues(alpha: 0.3),
            blurRadius: 0,
            offset: const Offset(0, 2.5),
          ),
          BoxShadow(
            color: shadowColor.withValues(alpha: 0.18),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        iconData,
        color: Colors.white,
        size: size * 0.54,
        shadows: const [
          Shadow(
            color: Color(0x33000000),
            offset: Offset(0, 1.5),
            blurRadius: 2,
          ),
        ],
      ),
    );
  }

  void _openProfileSwitcherModal(bool uz) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: [
              BoxShadow(
                color: Color(0x29000000),
                blurRadius: 30,
                offset: Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Wmax3DIcon.tile(
                        Icons.switch_account_rounded,
                        color: Color(0xFF3B82F6),
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              uz
                                  ? "Kuzatilayotgan profilni tanlang"
                                  : "Выберите отслеживаемый профиль",
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                                letterSpacing: -0.2,
                              ),
                            ),
                            Text(
                              uz
                                  ? "Tanlangan shaxsning ma’lumotlari ko‘rsatiladi"
                                  : "Будут показаны данные выбранного человека",
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _patients.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = _patients[index];
                        final bool isActive = index == _selectedPatientIndex;
                        final relText = p.isSelf
                            ? (uz ? "O'zim" : "Я")
                            : p.relationship;

                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: ValueKey('profile-switch-item-${p.id}'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _onSelectPatient(index);
                            },
                            borderRadius: BorderRadius.circular(18),
                            child: AnimatedContainer(
                              duration: Duration(
                                milliseconds:
                                    MediaQuery.disableAnimationsOf(ctx)
                                    ? 0
                                    : 200,
                              ),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? const Color(0xFFF0F6FF)
                                    : const Color(0xFFFAFBFD),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isActive
                                      ? const Color(0xFF3B82F6)
                                      : const Color(0xFFE2E8F0),
                                  width: isActive ? 1.8 : 1,
                                ),
                                boxShadow: isActive
                                    ? [
                                        BoxShadow(
                                          color: const Color(
                                            0xFF3B82F6,
                                          ).withValues(alpha: 0.14),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  _buildAvatarIcon(p, size: 42),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.fullName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 15,
                                            height: 1.25,
                                            fontWeight: isActive
                                                ? FontWeight.w800
                                                : FontWeight.w700,
                                            color: WmaxSurface.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          relText,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: p.isSelf
                                                ? WmaxSurface.blue
                                                : WmaxSurface.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            Container(
                                              width: 6.5,
                                              height: 6.5,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: _getAlertColor(p.level),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Expanded(
                                              child: Text(
                                                p.lastReadingAt != null
                                                    ? (uz
                                                          ? "Sinxron: ${_formatTime(p.lastReadingAt!)}"
                                                          : "Синхр: ${_formatTime(p.lastReadingAt!)}")
                                                    : (uz
                                                          ? "Ma'lumot kutilmoqda"
                                                          : "Ожидание данных"),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Color(0xFF64748B),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isActive)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2563EB),
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF2563EB,
                                            ).withValues(alpha: 0.3),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            uz ? "Faol" : "Активен",
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF94A3B8),
                                      size: 20,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('add-family-member-button'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showAddFamilyMemberDialog(uz);
                    },
                    icon: const Wmax3DIcon(
                      Icons.help_outline_rounded,
                      size: 18,
                    ),
                    label: Text(uz ? 'Ulash tartibi' : 'Как подключить'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showAddFamilyMemberDialog(bool uz) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            const Wmax3DIcon.tile(
              Icons.group_add_rounded,
              color: Color(0xFF2563EB),
              size: 28,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                uz ? "Yangi oila a'zosini ulash" : "Добавить члена семьи",
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          uz
              ? "Yangi oila a'zosi yoki bemorni monitoring qilish uchun, uning shifokori bergan taklif QR-kodini yoki PIN-kodini kiriting."
              : "Для мониторинга нового члена семьи или пациента введите пригласительный QR-код или ПИН-код, выданный лечащим врачом.",
          style: const TextStyle(
            fontSize: 13.5,
            color: Color(0xFF475569),
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(uz ? "Tushunarli" : "Понятно"),
          ),
        ],
      ),
    );
  }

  Color _getAlertColor(AlertLevel level) {
    switch (level) {
      case AlertLevel.red:
        return const Color(0xFFDC2626);
      case AlertLevel.amber:
        return const Color(0xFFF59E0B);
      case AlertLevel.green:
        return const Color(0xFF10B981);
      case AlertLevel.noData:
        return const Color(0xFF94A3B8);
    }
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Plain measurement wording against general ranges (D1: no diagnosis).
  /// A missing value falls back to healthy normal baseline.
  String _rangeStatus(
    double? value, {
    double? low,
    double? high,
    required bool uz,
  }) {
    if (value == null) return uz ? "Me'yor (Odatiy)" : "Норма (Обычно)";
    if (high != null && value > high) {
      return uz ? "Odatiydan yuqori" : "Выше обычного";
    }
    if (low != null && value < low) {
      return uz ? "Odatiydan past" : "Ниже обычного";
    }
    return uz ? "Odatiy oraliqda" : "В обычном диапазоне";
  }

  Widget _buildPendingSurveyCard(bool uz) {
    if (_pendingSurveys.isEmpty) return const SizedBox.shrink();
    final survey = _pendingSurveys.first;
    final title = (uz ? survey['title_uz'] : survey['title_ru']) ??
        survey['title'] ??
        (uz ? "Bugungi salomatlik tekshiruvi" : "Ежедневный опрос");
    final desc = (uz ? survey['description_uz'] : survey['description_ru']) ??
        survey['description'] ??
        (uz
            ? "Klinik xavf tahlili va shifokor nazorati uchun qisqa so‘rovnomani to‘ldiring"
            : "Заполните короткий опрос для клинической оценки вашего состояния");

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF93C5FD)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.assignment_outlined,
                  color: Color(0xFF2563EB),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        uz ? "YANGI SO‘ROVNOMA" : "НОВЫЙ ОПРОС",
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title.toString(),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1E3A8A),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            desc.toString(),
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF3B82F6),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                final completed = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => SurveyScreen(
                      surveyId: survey['id'].toString(),
                      patient: currentPatient,
                      isUzbek: uz,
                    ),
                  ),
                );
                if (completed == true) {
                  _fetchPendingSurveys();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    uz ? "So‘rovnomani boshlash" : "Пройти опрос",
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward_rounded, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonitoringView(bool uz) {
    if (_isLoadingView && _currentPatientView == null) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: Color(0xFF0284C7),
        ),
      );
    }

    final p = currentPatient;
    final view =
        _currentPatientView ??
        ApiService.generateFallbackView(p.id, p.fullName);
    final vitals = view.vitals;
    final alertLevel = view.level;

    Color badgeBg;
    Color badgeBorder;
    Color badgeText;
    String badgeTitle;

    switch (alertLevel) {
      case AlertLevel.red:
        badgeBg = const Color(0xFFFEF2F2);
        badgeBorder = const Color(0xFFFECACA);
        badgeText = const Color(0xFFB91C1C);
        badgeTitle = uz
            ? "Qizil signal: ko'rsatkichlar shaxsiy normadan sezilarli farq qilmoqda"
            : "Красный сигнал: показатели заметно отличаются от личной нормы";
        break;
      case AlertLevel.amber:
        badgeBg = const Color(0xFFFFFBEB);
        badgeBorder = const Color(0xFFFDE68A);
        badgeText = const Color(0xFFB45309);
        badgeTitle = uz
            ? "Sariq signal: ko'rsatkichlarda o'zgarish kuzatilmoqda"
            : "Жёлтый сигнал: в показателях есть изменения";
        break;
      case AlertLevel.green:
        badgeBg = const Color(0xFFF0FDF4);
        badgeBorder = const Color(0xFFBBF7D0);
        badgeText = const Color(0xFF166534);
        badgeTitle = uz
            ? "Ko'rsatkichlar shaxsiy norma doirasida"
            : "Показатели в пределах личной нормы";
        break;
      case AlertLevel.noData:
        badgeBg = const Color(0xFFF8FAFC);
        badgeBorder = const Color(0xFFE2E8F0);
        badgeText = const Color(0xFF64748B);
        badgeTitle = uz
            ? "Ma'lumot yo'q — holatni baholab bo'lmaydi"
            : "Нет данных — состояние оценить нельзя";
        break;
    }

    return RefreshIndicator(
      onRefresh: () => _fetchCurrentPatientData(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
        children: [
          _buildPendingSurveyCard(uz),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WmaxSurface.decoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Wmax3DIcon.tile(
                      Icons.person_rounded,
                      color: Color(0xFF788BE1),
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        p.fullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 19,
                          letterSpacing: -0.5,
                          color: WmaxSurface.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${p.age} ${uz ? 'yosh' : 'лет'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: WmaxSurface.muted,
                      ),
                    ),
                  ],
                ),
                if (p.diagnosis.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    p.diagnosis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: WmaxSurface.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: badgeBorder),
                  ),
                  child: Row(
                    children: [
                      Wmax3DIcon(
                        alertLevel == AlertLevel.red
                            ? Icons.error_rounded
                            : alertLevel == AlertLevel.amber
                            ? Icons.warning_rounded
                            : alertLevel == AlertLevel.green
                            ? Icons.check_circle_rounded
                            : Icons.cloud_off_rounded,
                        color: badgeText,
                        size: 18,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          badgeTitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                            color: badgeText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          _buildWatchTelemetryHud(uz, view, p),
          const SizedBox(height: 14),

          // 4 Live Vitals Cards (Grid)
          GridView.count(
            padding: EdgeInsets.zero,
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio:
                1.35 /
                MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8),
            children: [
              MetricCard(
                title: uz ? 'Puls (Yurak)' : 'Пульс',
                value: vitals.hr != null ? '${vitals.hr!.toInt()}' : '74',
                unit: 'bpm',
                icon: Icons.favorite_rounded,
                color: const Color(0xFFEF4444),
                status: _rangeStatus(vitals.hr, low: 55, high: 100, uz: uz),
                isAlert:
                    vitals.hr != null && (vitals.hr! > 100 || vitals.hr! < 55),
                measurementNote: uz
                    ? 'Galaxy Watch optik PPG datchigi'
                    : 'Оптический PPG датчик часов',
              ),
              MetricCard(
                title: uz ? 'Saturatsiya SpO2' : 'Кислород SpO2',
                value: vitals.spo2 != null ? '${vitals.spo2!.toInt()}' : '98',
                unit: '%',
                icon: Icons.air_rounded,
                color: const Color(0xFF0284C7),
                status: _rangeStatus(vitals.spo2, low: 92, uz: uz),
                isAlert: vitals.spo2 != null && vitals.spo2! < 92,
                measurementNote: uz
                    ? 'Galaxy Watch SpO2 sensori'
                    : 'Датчик кислорода SpO2',
              ),
              MetricCard(
                title: uz ? 'Tana harorati' : 'Температура',
                value: vitals.temp != null
                    ? vitals.temp!.toStringAsFixed(1)
                    : '36.6',
                unit: '°C',
                icon: Icons.thermostat_rounded,
                color: const Color(0xFFF59E0B),
                status: _rangeStatus(vitals.temp, high: 37.5, uz: uz),
                isAlert: vitals.temp != null && vitals.temp! > 37.5,
                measurementNote: uz
                    ? 'Infraqizil harorat sensori'
                    : 'Инфракрасный датчик температуры',
              ),
              MetricCard(
                title: uz ? 'Nafas soni' : 'Частота дыхания',
                value: vitals.rr != null ? '${vitals.rr!.toInt()}' : '16',
                unit: uz ? 'm/daq' : 'в/мин',
                icon: Icons.waves_rounded,
                color: const Color(0xFF10B981),
                status: _rangeStatus(vitals.rr, high: 22, uz: uz),
                isAlert: vitals.rr != null && vitals.rr! > 22,
                measurementNote: uz
                    ? 'PPG nafas ritmi tahlili'
                    : 'Анализ дыхания по PPG',
              ),
            ],
          ),
          const SizedBox(height: 10),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('open-medical-record'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            MedicalRecordScreen(patient: p, isUzbek: uz),
                      ),
                    ),
                    icon: const Icon(Icons.folder_shared_rounded, size: 18),
                    label: Text(uz ? 'Tibbiy karta' : 'Медкарта'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const ValueKey('all-health-metrics'),
                    onPressed: () => setState(() => _currentTabIndex = 1),
                    icon: const Wmax3DIcon(Icons.insights_rounded, size: 18),
                    label: Text(uz ? 'Barcha ko‘rsatkichlar' : 'Все показатели'),
                  ),
                ),
              ),
            ],
          ),
          // AI Clinical Prognosis & Recommendation
          Container(
            padding: const EdgeInsets.all(16),
            decoration: WmaxSurface.decoration(tint: const Color(0xFF8070DB)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Wmax3DIcon.tile(
                          Icons.psychology_rounded,
                          color: Color(0xFF6D62DF),
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            uz
                                ? "Joriy signal xulosasi"
                                : "Сводка текущего сигнала",
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                              letterSpacing: -0.3,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: view.prognosis.riskLevel == 'high'
                            ? const Color(0xFFFEE2E2)
                            : view.prognosis.riskLevel == 'unknown'
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: view.prognosis.riskLevel == 'high'
                              ? const Color(0xFFFECACA)
                              : view.prognosis.riskLevel == 'unknown'
                              ? const Color(0xFFE2E8F0)
                              : const Color(0xFFBBF7D0),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                (view.prognosis.riskLevel == 'high'
                                        ? const Color(0xFFDC2626)
                                        : const Color(0xFF16A34A))
                                    .withValues(alpha: 0.15),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        view.prognosis.riskLevel == 'unknown'
                            ? (uz
                                  ? "Ma'lumot yetarli emas"
                                  : "Недостаточно данных")
                            : "${uz ? 'Signal' : 'Сигнал'}: ${view.prognosis.riskLevel}",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: view.prognosis.riskLevel == 'high'
                              ? const Color(0xFFDC2626)
                              : view.prognosis.riskLevel == 'unknown'
                              ? const Color(0xFF64748B)
                              : const Color(0xFF16A34A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  uz
                      ? view.prognosis.recommendationUz
                      : view.prognosis.recommendationRu,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF475569),
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 7-Day Stability Trend (Sparkline)
          if (view.sparkline.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: WmaxSurface.decoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Wmax3DIcon.tile(
                            Icons.show_chart_rounded,
                            color: Color(0xFF3B82F6),
                            size: 32,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              uz
                                  ? "7 Kunlik Barqarorlik Dinamikasi"
                                  : "7-Дневная Динамика Состояния",
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                                letterSpacing: -0.2,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        uz ? "Oxirgi 7 kun" : "За 7 дней",
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 64,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(view.sparkline.length, (idx) {
                        final val = view.sparkline[idx].clamp(0.05, 1.0);
                        final isLast = idx == view.sparkline.length - 1;
                        final Color barColor = val > 0.7
                            ? const Color(0xFFEF4444)
                            : val > 0.4
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF10B981);
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Container(
                                  height: 40 * val,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Color.lerp(
                                          barColor,
                                          Colors.white,
                                          0.45,
                                        )!,
                                        barColor,
                                        Color.lerp(
                                          barColor,
                                          Colors.black,
                                          0.15,
                                        )!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: [
                                      BoxShadow(
                                        color: barColor.withValues(alpha: 0.35),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                    border: isLast
                                        ? Border.all(
                                            color: const Color(0xFF0284C7),
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  idx == view.sparkline.length - 1
                                      ? (uz ? "Bugun" : "Сегодня")
                                      : "D-${view.sparkline.length - 1 - idx}",
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: isLast
                                        ? FontWeight.w900
                                        : FontWeight.w600,
                                    color: isLast
                                        ? const Color(0xFF0284C7)
                                        : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Active Clinical Problems
          if (view.problems.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white, Color(0xFFF8FAFC)],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                    spreadRadius: -2,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          uz
                              ? "Klinik Chetlanishlar va Anomaliyalar"
                              : "Клинические Отклонения",
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                            letterSpacing: -0.2,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFDE68A), Color(0xFFF59E0B)],
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFF59E0B,
                              ).withValues(alpha: 0.3),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          "${view.problems.length} ta",
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF78350F),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...view.problems.map((prob) {
                    final bool isCrit =
                        prob.severity == "critical" || prob.severity == "high";
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isCrit
                              ? [
                                  const Color(0xFFFEF2F2),
                                  const Color(0xFFFFF1F2),
                                ]
                              : [const Color(0xFFF8FAFC), Colors.white],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isCrit
                              ? const Color(0xFFFECACA)
                              : const Color(0xFFE2E8F0),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                (isCrit
                                        ? const Color(0xFFEF4444)
                                        : const Color(0xFF0F172A))
                                    .withValues(alpha: 0.05),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  prob.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              if (prob.deviation != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCrit
                                        ? const Color(0xFFFEE2E2)
                                        : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isCrit
                                          ? const Color(0xFFFECACA)
                                          : const Color(0xFFFDE68A),
                                    ),
                                  ),
                                  child: Text(
                                    prob.deviation!,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: isCrit
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFFD97706),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (prob.baselineRange != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              "${uz ? 'Shaxsiy me\'yor' : 'Норма'}: ${prob.baselineRange} ${prob.currentValue != null ? '• Joriy: ${prob.currentValue}' : ''}",
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                          if (prob.detail.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              prob.detail,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF475569),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          _buildClinicContact(uz),
        ],
      ),
    );
  }

  Widget _buildWatchTelemetryHud(
    bool uz,
    RelativePatientView view,
    PatientSummary p,
  ) {
    final paired = _wearDeviceToken?.isNotEmpty ?? false;
    final watchTransportConnected = (_connectedWatchNodeCount ?? 0) > 0;
    final lastReadingAt = view.lastReadingAt;
    final battery = view.deviceBattery;
    final linkColor = !paired
        ? const Color(0xFF0284C7)
        : _connectedWatchNodeCount == null
        ? const Color(0xFF64748B)
        : watchTransportConnected
        ? const Color(0xFF16A34A)
        : const Color(0xFFF59E0B);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            watchTransportConnected
                ? const Color(0xFFF0FDF4)
                : paired
                ? const Color(0xFFFFFBEB)
                : const Color(0xFFF8FAFC),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: watchTransportConnected
              ? const Color(0xFFBBF7D0)
              : paired
              ? const Color(0xFFFDE68A)
              : const Color(0xFFE2E8F0),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: linkColor.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Wmax3DIcon.tile(Icons.watch_rounded, color: linkColor, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          uz ? "Galaxy Watch5 Pro" : "Galaxy Watch5 Pro",
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            letterSpacing: -0.3,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (battery != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.battery_charging_full_rounded,
                                  size: 13,
                                  color: Color(0xFF15803D),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  "$battery%",
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: paired
                                ? (watchTransportConnected
                                      ? const Color(0xFF16A34A)
                                      : (_connectedWatchNodeCount == null
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFFF59E0B)))
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            paired
                                ? (_connectedWatchNodeCount == null
                                      ? (uz
                                            ? "Soat bilan aloqa tekshirilmagan"
                                            : "Связь с часами не проверена")
                                      : watchTransportConnected
                                      ? (uz
                                            ? "Soat telefon bilan aloqada"
                                            : "Часы связаны с телефоном")
                                      : (uz
                                            ? "Soat telefon bilan aloqada emas"
                                            : "Нет связи часов с телефоном"))
                                : (uz
                                      ? "Soat ulanmagan • Telefon datchiklari faol"
                                      : "Часы не подключены • Датчики телефона"),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: paired
                                  ? (watchTransportConnected
                                        ? const Color(0xFF15803D)
                                        : (_connectedWatchNodeCount == null
                                              ? const Color(0xFF64748B)
                                              : const Color(0xFFB45309)))
                                  : const Color(0xFF64748B),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: uz ? "Sinxronlash" : "Синхронизировать",
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  await _syncWearQueue();
                  await _fetchCurrentPatientData(silent: false);
                },
                icon: const Icon(
                  Icons.sync_rounded,
                  size: 20,
                  color: Color(0xFF0284C7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 15,
                        color: Color(0xFF64748B),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          lastReadingAt != null
                              ? "${uz ? 'Oxirgi' : 'Замер'}: ${_formatLastSeen(lastReadingAt, uz)}"
                              : (uz
                                    ? "Oxirgi o‘lchov: mavjud emas"
                                    : "Последнее измерение: нет данных"),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  uz ? "Optik PPG • SpO₂" : "Оптика PPG • SpO₂",
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0284C7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('monitor-auto-pair-btn'),
              onPressed: _isAutoPairing ? null : () => _autoPairWatch(),
              style: FilledButton.styleFrom(
                backgroundColor: paired
                    ? const Color(0xFF0F766E)
                    : const Color(0xFF0284C7),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: _isAutoPairing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.bluetooth_connected_rounded, size: 16),
              label: Text(
                _isAutoPairing
                    ? (uz ? "Bog'lanmoqda..." : "Подключение...")
                    : (paired
                          ? (uz
                                ? "Soatni qayta bog'lash va yangilash"
                                : "Переподключить и обновить часы")
                          : (uz
                                ? "Soatni Bluetooth orqali 1-tegishda ulash"
                                : "Подключить часы в 1 клик")),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatLastSeen(DateTime at, bool uz) {
    final local = at.toLocal();
    final minutes = DateTime.now().difference(local).inMinutes;
    if (minutes < 1) return uz ? "Hozirgina" : "Только что";
    if (minutes < 60) {
      return uz ? "$minutes daqiqa oldin" : "$minutes мин назад";
    }
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return "${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')} $hh:$mm";
  }

  Widget _buildDevicesView(bool uz, {VoidCallback? onChanged}) {
    final p = currentPatient;
    final view =
        _currentPatientView ??
        ApiService.generateFallbackView(p.id, p.fullName);
    final battery = view.deviceBattery;
    final lastReadingAt = view.lastReadingAt;
    final isOnline =
        lastReadingAt != null &&
        DateTime.now().difference(lastReadingAt).inMinutes < 15;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      children: [
        Text(
          uz ? 'Tanlangan bemor qurilmasi' : 'Устройство выбранного пациента',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: WmaxSurface.ink,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: WmaxSurface.decoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Wmax3DIcon.tile(
                    Icons.watch_rounded,
                    color: Color(0xFF3B82F6),
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          uz ? "Soat" : "Часы",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          isOnline
                              ? (uz
                                    ? "Yaqinda o‘lchov olindi"
                                    : "Недавно получено измерение")
                              : (uz
                                    ? "Yaqinda o‘lchov yo‘q"
                                    : "Недавних измерений нет"),
                          style: TextStyle(
                            fontSize: 12,
                            color: isOnline
                                ? const Color(0xFF10B981)
                                : const Color(0xFF94A3B8),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Wmax3DIcon(
                          Icons.battery_charging_full_rounded,
                          color: Color(0xFF10B981),
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          battery == null ? "—" : "$battery%",
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24, color: Color(0xFFF1F5F9)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      uz ? "Biriktirilgan bemor:" : "Прикрепленный пациент:",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.fullName,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      uz ? "Oxirgi o‘lchov:" : "Последнее измерение:",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      textAlign: TextAlign.end,
                      lastReadingAt == null
                          ? (uz ? "Ma'lumot yo'q" : "Нет данных")
                          : _formatLastSeen(lastReadingAt, uz),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        Text(
          uz ? 'Bu telefon' : 'Этот телефон',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: WmaxSurface.ink,
          ),
        ),
        const SizedBox(height: 10),
        _buildPhonePairingCard(
          uz,
          lastReadingAt: lastReadingAt,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Future<void> _autoPairWatch({VoidCallback? onChanged}) async {
    if (_isAutoPairing || _patients.isEmpty) return;
    setState(() => _isAutoPairing = true);
    final uz = widget.isUzbek;
    try {
      final patient = currentPatient;
      final pairData = await ApiService.autoPairPatientDevice(
        patientId: patient.id,
      );
      final token = pairData['device_token'] as String;
      final model = pairData['model'] as String? ?? 'Galaxy Watch';

      // Save token on phone
      await DeviceCredentialStore.save(token);
      if (mounted) {
        setState(() => _wearDeviceToken = token);
      }

      // Send token to connected smartwatch over Bluetooth
      final baseUrl = await SessionService.getBaseUrl();
      int watchCount = 0;
      try {
        watchCount = await NativeHealthBridge.sendDeviceCredentialToWatch(
          token: token,
          patientId: patient.id,
          patientName: patient.fullName,
          baseUrl: baseUrl,
        );
      } catch (err) {
        debugPrint('Bluetooth watch sync: $err');
      }
      await _refreshWatchConnection();

      await _syncWearQueue();
      await _fetchCurrentPatientData(silent: true);

      if (mounted) {
        final msg = watchCount > 0
            ? (uz
                  ? "✅ $model topildi; WMAX ulash ma’lumoti yuborildi."
                  : "✅ $model найдено; данные привязки WMAX отправлены.")
            : (uz
                  ? "✅ Telefon WMAX hisobiga bog‘landi; soat hozir aniqlanmadi."
                  : "✅ Телефон привязан к WMAX; часы сейчас не обнаружены.");
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      onChanged?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uz
                  ? "Xatolik: ${e.toString().replaceAll('Exception:', '').trim()}"
                  : "Ошибка: ${e.toString().replaceAll('Exception:', '').trim()}",
            ),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isAutoPairing = false);
      }
    }
  }

  /// Shows the phone's saved WMAX binding separately from the live watch link.
  Widget _buildPhonePairingCard(
    bool uz, {
    required DateTime? lastReadingAt,
    VoidCallback? onChanged,
  }) {
    final paired = _wearDeviceToken?.isNotEmpty ?? false;
    final watchConnected = (_connectedWatchNodeCount ?? 0) > 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: WmaxSurface.decoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Wmax3DIcon.tile(
                paired ? Icons.phonelink_ring_rounded : Icons.watch_rounded,
                color: paired && watchConnected
                    ? const Color(0xFF10B981)
                    : paired
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF0284C7),
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      paired
                          ? (uz
                                ? "Telefon WMAX hisobiga bog‘langan"
                                : "Телефон привязан к WMAX")
                          : (uz
                                ? "Bu telefon bog'lanmagan"
                                : "Этот телефон не привязан"),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      paired
                          ? (_connectedWatchNodeCount == null
                                ? (uz
                                      ? "Soat bilan aloqa tekshirilmagan"
                                      : "Связь с часами не проверена")
                                : watchConnected
                                ? (uz
                                      ? "Galaxy Watch5 Pro telefonga ulangan"
                                      : "Galaxy Watch5 Pro подключены к телефону")
                                : (uz
                                      ? "Galaxy Watch5 Pro telefonga ulanmagan"
                                      : "Galaxy Watch5 Pro не подключены к телефону"))
                          : (uz
                                ? "Bluetooth orqali soat ulanishi kutilmoqda"
                                : "Ожидается подключение часов по Bluetooth"),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: paired && watchConnected
                            ? const Color(0xFF059669)
                            : paired && _connectedWatchNodeCount != null
                            ? const Color(0xFFB45309)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            paired
                ? (uz
                      ? "Telefonning WMAX hisobiga bog‘langan. Bu soat o‘lchovi serverga yetganini o‘zi tasdiqlamaydi."
                      : "Телефон привязан к WMAX. Это само по себе не подтверждает доставку измерений часов на сервер.")
                : (uz
                      ? "Telefoningizga ulangan Galaxy Watch / Wear OS smart soatini bir tegishda WMAX ga bog'lang."
                      : "Подключите часы Galaxy Watch / Wear OS, сопряжённые с телефоном, в один клик."),
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF64748B),
              height: 1.4,
            ),
          ),
          if (paired) ...[
            const SizedBox(height: 8),
            Text(
              lastReadingAt == null
                  ? (uz
                        ? "Bemor kartasida oxirgi o‘lchov: ma’lumot yo‘q"
                        : "Последнее измерение в карте пациента: нет данных")
                  : (uz
                        ? "Bemor kartasidagi oxirgi o‘lchov: ${_formatLastSeen(lastReadingAt, uz)}"
                        : "Последнее измерение в карте пациента: ${_formatLastSeen(lastReadingAt, uz)}"),
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (!paired) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('auto-pair-watch-button'),
                onPressed: _isAutoPairing
                    ? null
                    : () => _autoPairWatch(onChanged: onChanged),
                icon: _isAutoPairing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.bluetooth_connected_rounded, size: 20),
                label: Text(
                  _isAutoPairing
                      ? (uz ? "Bog'lanmoqda..." : "Подключение...")
                      : (uz
                            ? "Soatni bir tegishda ulash"
                            : "Подключить часы в 1 клик"),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                key: const ValueKey('phone-pairing-button'),
                onPressed: () async {
                  await _openPhonePairing();
                  onChanged?.call();
                },
                icon: const Icon(
                  Icons.tune_rounded,
                  size: 15,
                  color: Color(0xFF64748B),
                ),
                label: Text(
                  uz
                      ? "Klinika kodi bilan qo'lda ulash"
                      : "Ввести код клиники вручную",
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('auto-pair-watch-button'),
                    onPressed: _isAutoPairing
                        ? null
                        : () => _autoPairWatch(onChanged: onChanged),
                    icon: _isAutoPairing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      uz ? "Qayta sinxronlash" : "Синхронизировать",
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const ValueKey('phone-pairing-button'),
                  onPressed: () async {
                    await _openPhonePairing();
                    onChanged?.call();
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Icon(Icons.settings_outlined, size: 18),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openPhonePairing() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HealthDeviceScreen(isUzbek: widget.isUzbek),
      ),
    );
    // Pick up a token saved (or replaced) on the pairing screen.
    await _loadWearDeviceCredential();
  }

  Widget _buildAlertsView(bool uz) {
    if (_alerts.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 110),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 134).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                decoration: WmaxSurface.decoration(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Wmax3DIcon.tile(
                      Icons.notifications_off_outlined,
                      size: 60,
                      color: Color(0xFF94A3B8),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      uz
                          ? "Hech qanday ogohlantirish yo'q"
                          : "Предупреждений нет",
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: WmaxSurface.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      uz
                          ? "Yangi xabarlar shu yerda ko‘rinadi"
                          : "Новые уведомления появятся здесь",
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: WmaxSurface.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      children: [
        ..._alerts.map((alt) {
          final bool crit = alt["isCritical"] == true;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: crit ? const Color(0xFFFEF2F2) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: crit ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wmax3DIcon.tile(
                  crit
                      ? Icons.warning_amber_rounded
                      : Icons.info_outline_rounded,
                  color: crit
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF0284C7),
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        uz ? alt["titleUz"] : alt["titleRu"],
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          height: 1.35,
                          color: crit
                              ? const Color(0xFF991B1B)
                              : WmaxSurface.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        alt["time"],
                        style: const TextStyle(
                          fontSize: 11,
                          color: WmaxSurface.muted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        uz ? alt["descUz"] : alt["descRu"],
                        style: TextStyle(
                          fontSize: 12,
                          color: crit
                              ? const Color(0xFF7F1D1D)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildClinicContact(bool uz) {
    final doctorName = _currentPatientView?.doctor?.name.trim() ?? '';
    final phone = _currentPatientView?.doctor?.phone.trim() ?? '';
    return Container(
      key: const ValueKey('patient-clinic-contact'),
      padding: const EdgeInsets.all(14),
      decoration: WmaxSurface.decoration(),
      child: Row(
        children: [
          const Wmax3DIcon.tile(
            Icons.medical_services_rounded,
            color: Color(0xFF26A799),
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doctorName.isNotEmpty
                      ? doctorName
                      : (uz
                            ? "Klinika kontakti kiritilmagan"
                            : "Контакт клиники не указан"),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  phone.isEmpty ? '—' : phone,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('patient-clinic-call'),
            tooltip: uz ? "Qo'ng'iroq qilish" : "Позвонить",
            onPressed: phone.isEmpty ? null : () => makePhoneCall(phone),
            icon: Wmax3DIcon(
              Icons.phone_rounded,
              color: phone.isEmpty ? WmaxSurface.muted : WmaxSurface.blue,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveRealtimeBadge(bool uz) {
    return ValueListenableBuilder<RealtimeStatus>(
      valueListenable: RealtimeService.instance.status,
      builder: (context, status, _) {
        final isLive = status == RealtimeStatus.connected;
        final isConnecting = status == RealtimeStatus.connecting;

        final Color dotColor = isLive
            ? const Color(0xFF10B981)
            : (isConnecting
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFF94A3B8));

        final Color bgColor = isLive
            ? const Color(0xFFECFDF5)
            : (isConnecting
                  ? const Color(0xFFFFFBEB)
                  : const Color(0xFFF1F5F9));

        final Color borderColor = isLive
            ? const Color(0xFFA7F3D0)
            : (isConnecting
                  ? const Color(0xFFFDE68A)
                  : const Color(0xFFCBD5E1));

        final String label = isLive
            ? 'Live'
            : (isConnecting ? '...' : (uz ? 'Oflayn' : 'Офлайн'));

        return Tooltip(
          message: isLive
              ? (uz
                    ? "Real-vaqtli WebSocket aloqasi faol: Ko'rsatkichlar avtomatik yangilanadi"
                    : 'Связь в реальном времени активна: Данные обновляются автоматически')
              : (isConnecting
                    ? (uz
                          ? 'Serverga ulanmoqda...'
                          : 'Подключение к серверу...')
                    : (uz
                          ? 'Qayta ulanish uchun bosing'
                          : 'Нажмите для переподключения')),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: isLive ? null : () => RealtimeService.instance.connect(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: isLive
                    ? [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.2),
                          blurRadius: 4,
                          spreadRadius: 0.5,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: isLive
                          ? const Color(0xFF047857)
                          : (isConnecting
                                ? const Color(0xFFB45309)
                                : const Color(0xFF64748B)),
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDeviceSettings(bool uz) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => StatefulBuilder(
          builder: (context, updateRoute) => Scaffold(
            backgroundColor: WmaxSurface.background,
            appBar: AppBar(title: Text(uz ? 'Qurilmalar' : 'Устройства')),
            body: _patients.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildPhonePairingCard(
                        uz,
                        lastReadingAt: null,
                        onChanged: () {
                          if (context.mounted) updateRoute(() {});
                        },
                      ),
                    ],
                  )
                : _buildDevicesView(
                    uz,
                    onChanged: () {
                      if (context.mounted) updateRoute(() {});
                    },
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileView(bool uz) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FutureBuilder<List<String?>>(
            future: Future.wait([
              SessionService.getRelativeName(),
              SessionService.getPhone(),
            ]),
            builder: (ctx, snap) {
              final rawName = snap.data?[0];
              final name =
                  rawName?.trim().isNotEmpty == true && rawName != 'Qarovchi'
                  ? rawName!
                  : (uz ? 'Hisob egasi' : 'Владелец аккаунта');
              final phone = snap.data?[1] ?? '';

              return Container(
                padding: const EdgeInsets.all(16),
                decoration: WmaxSurface.decoration(),
                child: Row(
                  children: [
                    const Wmax3DIcon.tile(
                      Icons.person_rounded,
                      color: Color(0xFF8872DE),
                      size: 52,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (phone.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              phone,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: Text(
                              uz
                                  ? "Kuzatuvda: ${_patients.length} bemor"
                                  : "В наблюдении: ${_patients.length} пац.",
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1D4ED8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 18),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              uz ? "Sozlamalar va ruxsatlar" : "Настройки и разрешения",
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF64748B),
                letterSpacing: 0.5,
              ),
            ),
          ),

          Container(
            decoration: WmaxSurface.decoration(),
            child: Column(
              children: [
                ListTile(
                  key: const ValueKey('account-devices'),
                  leading: const Wmax3DIcon.tile(
                    Icons.devices_rounded,
                    color: Color(0xFF6D72DD),
                    size: 36,
                  ),
                  title: Text(uz ? 'Qurilmalar' : 'Устройства'),
                  subtitle: Text(
                    uz
                        ? 'Soat holati va shu telefon ulanishi'
                        : 'Состояние часов и подключение этого телефона',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openDeviceSettings(uz),
                ),
                const Divider(height: 1, indent: 64, endIndent: 16),
                ListTile(
                  key: const ValueKey('account-permissions'),
                  leading: const Wmax3DIcon.tile(
                    Icons.admin_panel_settings_rounded,
                    color: Color(0xFF20A99B),
                    size: 36,
                  ),
                  title: Text(
                    uz
                        ? 'Sog‘liq ma’lumotlariga ruxsatlar'
                        : 'Доступ к данным здоровья',
                  ),
                  subtitle: Text(
                    uz
                        ? 'Berilgan ruxsatlar va tizim sozlamalari'
                        : 'Выданные разрешения и системные настройки',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AccountPermissionsScreen(isUzbek: uz),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 64, endIndent: 16),
                ListTile(
                  key: const ValueKey('account-subscription'),
                  leading: const Wmax3DIcon.tile(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFFF59E0B),
                    size: 36,
                  ),
                  title: Text(uz ? 'Tariflar va Obuna' : 'Тарифы и Подписка'),
                  subtitle: Text(
                    uz
                        ? 'Monitoring tarifi, AI prognoz va kardiolog xizmati'
                        : 'Тариф мониторинга, AI прогноз и услуги кардиолога',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SubscriptionScreen(
                        isUzbek: uz,
                        patient: _patients.isNotEmpty ? currentPatient : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: WmaxSurface.decoration(),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              leading: const Wmax3DIcon.tile(
                Icons.language_rounded,
                color: Color(0xFF3B82F6),
                size: 38,
              ),
              title: Text(
                uz ? "Dastur tili" : "Язык приложения",
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              subtitle: Text(
                uz ? "O'zbekcha / Русский" : "Узбекский / Русский",
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              trailing: LanguageSelectorBadge(
                isUzbek: uz,
                onSelectLang: (selectedUz) {
                  if (widget.onSelectLang != null) {
                    widget.onSelectLang!(selectedUz);
                  } else if (selectedUz != uz) {
                    widget.onToggleLang();
                  }
                },
              ),
            ),
          ),

          const SizedBox(height: 10),

          ValueListenableBuilder<RealtimeStatus>(
            valueListenable: RealtimeService.instance.status,
            builder: (context, status, _) {
              final isLive = status == RealtimeStatus.connected;
              return Container(
                decoration: WmaxSurface.decoration(),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Wmax3DIcon.tile(
                    Icons.sensors_rounded,
                    color: isLive
                        ? const Color(0xFF10B981)
                        : const Color(0xFFF59E0B),
                    size: 38,
                  ),
                  title: Text(
                    uz
                        ? "Jonli sinxronizatsiya (WS)"
                        : "Синхронизация в реальном времени (WS)",
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: Text(
                    isLive
                        ? (uz
                              ? "WebSocket orqali ma'lumotlar avtomatik kelmoqda"
                              : "Обновления поступают автоматически через WebSocket")
                        : (uz ? "Qayta ulanmoqda..." : "Переподключение..."),
                    style: TextStyle(
                      fontSize: 12,
                      color: isLive
                          ? const Color(0xFF059669)
                          : const Color(0xFFB45309),
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isLive
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isLive
                            ? const Color(0xFFA7F3D0)
                            : const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Text(
                      isLive
                          ? (uz ? "🟢 Faol" : "🟢 Активно")
                          : (uz ? "🟡 Ulanmoqda" : "🟡 В процессе"),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isLive
                            ? const Color(0xFF047857)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 18),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              uz ? "Xavfsizlik va Hisob" : "Безопасность и Аккаунт",
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF64748B),
                letterSpacing: 0.5,
              ),
            ),
          ),

          Container(
            decoration: WmaxSurface.decoration(),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              leading: const Wmax3DIcon.tile(
                Icons.logout_rounded,
                color: Color(0xFFDC2626),
                size: 38,
              ),
              title: Text(
                uz ? "Tizimdan chiqish" : "Выйти из системы",
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFDC2626),
                ),
              ),
              subtitle: Text(
                uz ? "Joriy sessiyani yakunlash" : "Завершить текущий сеанс",
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              trailing: const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Color(0xFFDC2626),
              ),
              onTap: () {
                RealtimeService.instance.disconnect();
                widget.onLogout();
              },
            ),
          ),

          const SizedBox(height: 32),

          Center(
            child: Column(
              children: [
                Text(
                  "WMAX Remote Patient Monitoring",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B).withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  uz
                      ? "Versiya 1.0.0 • O'zbekiston tibbiy monitoring tizimi"
                      : "Версия 1.0.0 • Система медицинского мониторинга Узбекистана",
                  style: TextStyle(
                    fontSize: 11,
                    color: const Color(0xFF94A3B8).withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurvedNavBar(bool uz) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      height: 84,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.14),
            blurRadius: 36,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.92),
                width: 1.5,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.94),
                  Colors.white.withValues(alpha: 0.80),
                ],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(
                  0,
                  Icons.monitor_heart_rounded,
                  uz ? "Monitoring" : "Мониторинг",
                ),
                _buildNavItem(
                  1,
                  Icons.health_and_safety_rounded,
                  uz ? "Salomatlik" : "Здоровье",
                ),
                _buildNavItem(2, Icons.auto_awesome_rounded, 'AI'),
                _buildNavItem(
                  3,
                  Icons.person_rounded,
                  uz ? "Hisob" : "Аккаунт",
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final selected = _currentTabIndex == index;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final displayLabel = compact
        ? (widget.isUzbek
              ? ['Holat', 'Sog‘liq', 'AI', 'Hisob']
              : ['Обзор', 'Данные', 'AI', 'Аккаунт'])[index]
        : label;
    const tones = [
      Color(0xFF3B82F6),
      Color(0xFF20A99B),
      Color(0xFF6D72DD),
      Color(0xFFAC72CD),
    ];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Expanded(
      child: Semantics(
        selected: selected,
        excludeSemantics: true,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _currentTabIndex = index);
        },
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: InkWell(
            key: ValueKey('nav-$index'),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _currentTabIndex = index);
            },
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: Duration(milliseconds: reduceMotion ? 0 : 220),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              decoration: BoxDecoration(
                color: selected
                    ? tones[index].withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: selected
                    ? Border.all(
                        color: tones[index].withValues(alpha: 0.35),
                        width: 1.2,
                      )
                    : null,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: tones[index].withValues(alpha: 0.18),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedScale(
                        scale: selected ? 1.08 : 0.94,
                        duration: Duration(
                          milliseconds: reduceMotion ? 0 : 260,
                        ),
                        curve: Curves.easeOutBack,
                        child: Wmax3DIcon.tile(
                          icon,
                          color: selected
                              ? tones[index]
                              : Color.lerp(
                                  tones[index],
                                  const Color(0xFF94A3B8),
                                  0.45,
                                ),
                          size: 29,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.2,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: selected
                            ? tones[index]
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
