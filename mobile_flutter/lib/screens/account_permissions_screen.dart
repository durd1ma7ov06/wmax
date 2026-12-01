import 'package:flutter/material.dart';

import '../services/native_health_bridge.dart';
import '../widgets/wmax_3d_icon.dart';
import '../widgets/wmax_surface.dart';

/// Reads this phone's current native grants without requesting new permissions.
class AccountPermissionsScreen extends StatefulWidget {
  final bool isUzbek;

  const AccountPermissionsScreen({super.key, required this.isUzbek});

  @override
  State<AccountPermissionsScreen> createState() =>
      _AccountPermissionsScreenState();
}

class _AccountPermissionsScreenState extends State<AccountPermissionsScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _platform;
  Set<String> _granted = const {};
  bool _loading = true;
  bool _failed = false;
  bool _openingSettings = false;
  bool _requestingPermissions = false;
  String? _settingsError;
  int _request = 0;
  String _t(String uz, String ru) => widget.isUzbek ? uz : ru;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _request++;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
      _settingsError = null;
    });
    try {
      final results = await Future.wait<Object>([
        NativeHealthBridge.getHealthPlatformStatus(),
        NativeHealthBridge.grantedHealthDataPermissions(),
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _platform = results[0] as Map<String, dynamic>;
        _granted = results[1] as Set<String>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _platform = null;
        _granted = const {};
        _loading = false;
        _failed = true;
      });
    }
  }

  bool get _healthKit =>
      _platform?['health_platform'] == 'healthkit' ||
      _platform?['healthkit_available'] == true;
  bool get _canManage =>
      !_healthKit && _platform?['health_connect_available'] == true;

  Future<void> _openSettings() async {
    if (!_canManage || _openingSettings) return;
    setState(() {
      _openingSettings = true;
      _settingsError = null;
    });
    try {
      await NativeHealthBridge.openHealthConnectSettings();
      if (mounted) await _refresh();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _settingsError = _t(
          'Sozlamalar ochilmadi. Qayta urinib ko‘ring.',
          'Не удалось открыть настройки. Повторите попытку.',
        ),
      );
    } finally {
      if (mounted) setState(() => _openingSettings = false);
    }
  }

  Future<void> _requestPermissions() async {
    if (_healthKit ||
        _platform?['health_connect_available'] != true ||
        _requestingPermissions) {
      return;
    }
    setState(() {
      _requestingPermissions = true;
      _settingsError = null;
    });
    try {
      await NativeHealthBridge.requestHealthDataPermissions();
      if (mounted) await _refresh();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _settingsError = _t(
          'Ruxsat oynasi ochilmadi. Qayta urinib ko‘ring.',
          'Не удалось открыть запрос разрешений. Повторите попытку.',
        ),
      );
    } finally {
      if (mounted) setState(() => _requestingPermissions = false);
    }
  }

  /// The native Android reader returns permission names; the UI uses categories.
  _PermissionCategory? _category(String permission) {
    final key = permission.split('.').last;
    final uz = widget.isUzbek;
    return switch (key) {
      'READ_HEART_RATE' => _PermissionCategory(
        'pulse',
        uz ? 'Puls' : 'Пульс',
        Icons.favorite_rounded,
      ),
      'READ_RESTING_HEART_RATE' => _PermissionCategory(
        'resting-pulse',
        uz ? 'Tinch holatdagi puls' : 'Пульс в покое',
        Icons.favorite_border_rounded,
      ),
      'READ_HEART_RATE_VARIABILITY' => _PermissionCategory(
        'hrv',
        uz ? 'Yurak urishi o‘zgaruvchanligi' : 'Вариабельность пульса',
        Icons.monitor_heart_rounded,
      ),
      'READ_OXYGEN_SATURATION' => _PermissionCategory(
        'oxygen',
        uz ? 'Qondagi kislorod' : 'Кислород в крови',
        Icons.water_drop_rounded,
      ),
      'READ_RESPIRATORY_RATE' => _PermissionCategory(
        'respiration',
        uz ? 'Nafas soni' : 'Частота дыхания',
        Icons.air_rounded,
      ),
      'READ_SKIN_TEMPERATURE' => _PermissionCategory(
        'skin-temperature',
        uz ? 'Teri harorati' : 'Температура кожи',
        Icons.thermostat_rounded,
      ),
      'READ_BODY_TEMPERATURE' => _PermissionCategory(
        'body-temperature',
        uz ? 'Tana harorati' : 'Температура тела',
        Icons.device_thermostat_rounded,
      ),
      'READ_BLOOD_PRESSURE' => _PermissionCategory(
        'pressure',
        uz ? 'Qon bosimi' : 'Давление',
        Icons.bloodtype_rounded,
      ),
      'READ_BLOOD_GLUCOSE' => _PermissionCategory(
        'glucose',
        uz ? 'Qondagi glyukoza' : 'Глюкоза крови',
        Icons.opacity_rounded,
      ),
      'READ_WEIGHT' => _PermissionCategory(
        'weight',
        uz ? 'Vazn' : 'Вес',
        Icons.monitor_weight_rounded,
      ),
      'READ_BODY_FAT' => _PermissionCategory(
        'body-fat',
        uz ? 'Tana yog‘i ulushi' : 'Доля жира',
        Icons.percent_rounded,
      ),
      'READ_STEPS' => _PermissionCategory(
        'steps',
        uz ? 'Qadamlar' : 'Шаги',
        Icons.directions_walk_rounded,
      ),
      'READ_DISTANCE' => _PermissionCategory(
        'distance',
        uz ? 'Masofa' : 'Расстояние',
        Icons.route_rounded,
      ),
      'READ_SPEED' => _PermissionCategory(
        'speed',
        uz ? 'Tezlik' : 'Скорость',
        Icons.speed_rounded,
      ),
      'READ_ACTIVE_CALORIES_BURNED' => _PermissionCategory(
        'active-energy',
        uz ? 'Faol sarflangan energiya' : 'Активный расход энергии',
        Icons.local_fire_department_rounded,
      ),
      'READ_TOTAL_CALORIES_BURNED' => _PermissionCategory(
        'total-energy',
        uz ? 'Jami sarflangan energiya' : 'Общий расход энергии',
        Icons.local_fire_department_rounded,
      ),
      'READ_FLOORS_CLIMBED' => _PermissionCategory(
        'floors',
        uz ? 'Ko‘tarilgan qavatlar' : 'Подъём по этажам',
        Icons.stairs_rounded,
      ),
      'READ_ELEVATION_GAINED' => _PermissionCategory(
        'elevation',
        uz ? 'Ko‘tarilgan balandlik' : 'Набранная высота',
        Icons.terrain_rounded,
      ),
      'READ_SLEEP' => _PermissionCategory(
        'sleep',
        uz ? 'Uyqu' : 'Сон',
        Icons.bedtime_rounded,
      ),
      'READ_EXERCISE' => _PermissionCategory(
        'exercise',
        uz ? 'Mashg‘ulotlar' : 'Тренировки',
        Icons.fitness_center_rounded,
      ),
      'READ_VO2_MAX' => _PermissionCategory(
        'vo2',
        'VO₂ max',
        Icons.directions_run_rounded,
      ),
      _ => null,
    };
  }

  Widget _card({required Widget child}) => Container(
    padding: const EdgeInsets.all(18),
    margin: const EdgeInsets.only(bottom: 14),
    decoration: WmaxSurface.decoration(),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final platform = _platform;
    final healthConnectAvailable = platform?['health_connect_available'];
    final healthKitAvailable = platform?['healthkit_available'];
    final knownAvailability =
        healthConnectAvailable is bool || healthKitAvailable is bool;
    final available =
        healthConnectAvailable == true || healthKitAvailable == true;
    final categories = <String, _PermissionCategory>{};
    var otherPermissions = 0;
    for (final permission in _granted) {
      final category = _category(permission);
      if (category == null) {
        otherPermissions++;
      } else {
        categories[category.key] = category;
      }
    }
    final provider = _healthKit
        ? 'Apple Health'
        : healthConnectAvailable is bool
        ? 'Health Connect'
        : _t('Sog‘liq platformasi', 'Платформа здоровья');
    return Scaffold(
      backgroundColor: WmaxSurface.background,
      appBar: AppBar(
        backgroundColor: WmaxSurface.background,
        scrolledUnderElevation: 0,
        title: Text(
          _t('Ruxsatlar', 'Разрешения'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const ValueKey('permissions-refresh'),
            tooltip: _t('Holatni yangilash', 'Обновить статус'),
            onPressed: _loading ? null : _refresh,
            icon: const Wmax3DIcon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && platform == null
          ? Center(
              child: CircularProgressIndicator(
                semanticsLabel: _t(
                  'Ruxsatlar tekshirilmoqda',
                  'Проверка разрешений',
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: [
                      if (_loading) const LinearProgressIndicator(),
                      Text(
                        _t(
                          'Bu telefonning sog‘liq ma’lumotlariga kirish ruxsatlari.',
                          'Разрешения на доступ к данным здоровья на этом телефоне.',
                        ),
                        style: const TextStyle(
                          color: WmaxSurface.muted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_failed)
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Wmax3DIcon.tile(
                                Icons.error_outline_rounded,
                                color: WmaxSurface.muted,
                                size: 40,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _t(
                                  'Ruxsatlar holatini tekshirib bo‘lmadi.',
                                  'Не удалось проверить состояние разрешений.',
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextButton(
                                onPressed: _refresh,
                                child: Text(_t('Qayta urinish', 'Повторить')),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        _card(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wmax3DIcon.tile(
                                Icons.health_and_safety_rounded,
                                size: 40,
                                color: available
                                    ? WmaxSurface.blue
                                    : WmaxSurface.muted,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      provider,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: WmaxSurface.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      !knownAvailability
                                          ? _t(
                                              'Platforma holati haqida ma’lumot yo‘q',
                                              'Нет сведений о состоянии платформы',
                                            )
                                          : available
                                          ? _t(
                                              'Telefonda mavjud',
                                              'Доступна на телефоне',
                                            )
                                          : _t(
                                              'Bu telefonda mavjud emas',
                                              'Недоступна на этом телефоне',
                                            ),
                                      style: const TextStyle(
                                        color: WmaxSurface.muted,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _t(
                                  'Ruxsat berilgan toifalar',
                                  'Разрешённые категории',
                                ),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: WmaxSurface.ink,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (_healthKit)
                                Text(
                                  _t(
                                    'Apple Health o‘qish ruxsatlarini to‘liq ko‘rsatmaydi. Ruxsatlarni iOS’dagi Health ilovasi sozlamalarida tekshiring.',
                                    'Apple Health не раскрывает полный список разрешений на чтение. Проверьте доступ в настройках приложения «Здоровье» в iOS.',
                                  ),
                                  style: const TextStyle(
                                    color: WmaxSurface.muted,
                                    height: 1.5,
                                  ),
                                )
                              else if (_granted.isEmpty)
                                Text(
                                  _t(
                                    'WMAXga hali o‘qish ruxsati berilmagan. Quyidagi tugma orqali toifalarni tanlang.',
                                    'WMAX ещё не разрешён доступ к чтению данных. Выберите категории кнопкой ниже.',
                                  ),
                                  style: const TextStyle(
                                    color: WmaxSurface.muted,
                                    height: 1.5,
                                  ),
                                ),
                              if (!_healthKit) ...[
                                for (final category in categories.values)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      children: [
                                        Wmax3DIcon(
                                          category.icon,
                                          size: 22,
                                          color: WmaxSurface.blue,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            category.label,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                          color: Color(0xFF15803D),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (otherPermissions > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      _t(
                                        'Boshqa ruxsatlar: $otherPermissions',
                                        'Другие разрешения: $otherPermissions',
                                      ),
                                      style: const TextStyle(
                                        color: WmaxSurface.muted,
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                        if (_canManage)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: FilledButton.icon(
                              key: const ValueKey('request-health-permissions'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                              ),
                              onPressed: _requestingPermissions || _loading
                                  ? null
                                  : _requestPermissions,
                              icon: _requestingPermissions
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Wmax3DIcon(
                                      Icons.health_and_safety_rounded,
                                      size: 20,
                                    ),
                              label: Text(
                                _t(
                                  'WMAX uchun ruxsat berish',
                                  'Разрешить доступ WMAX',
                                ),
                              ),
                            ),
                          ),
                        if (_settingsError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              _settingsError!,
                              style: const TextStyle(color: Color(0xFFB42318)),
                            ),
                          ),
                        if (_canManage)
                          FilledButton.icon(
                            key: const ValueKey('manage-health-permissions'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            onPressed: _openingSettings || _loading
                                ? null
                                : _openSettings,
                            icon: _openingSettings
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Wmax3DIcon(
                                    Icons.settings_rounded,
                                    size: 20,
                                  ),
                            label: Text(
                              _t(
                                'Ruxsatlarni boshqarish',
                                'Управление разрешениями',
                              ),
                            ),
                          ),
                      ],
                      if (_settingsError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _settingsError!,
                              style: const TextStyle(color: Color(0xFFBE123C)),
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
}

class _PermissionCategory {
  final String key;
  final String label;
  final IconData icon;
  const _PermissionCategory(this.key, this.label, this.icon);
}
