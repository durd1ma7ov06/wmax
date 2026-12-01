import 'package:flutter/material.dart';

import '../api/patient_record_api.dart';
import '../api/api_service.dart';
import '../models/models.dart';
import '../widgets/wmax_3d_icon.dart';
import '../widgets/wmax_surface.dart';

/// Patient-entered observations stay separate from clinician diagnoses/prescriptions.
class MedicalRecordScreen extends StatefulWidget {
  final PatientSummary patient;
  final bool isUzbek;
  final PatientRecordApi? api;

  const MedicalRecordScreen({
    super.key,
    required this.patient,
    required this.isUzbek,
    this.api,
  });

  @override
  State<MedicalRecordScreen> createState() => _MedicalRecordScreenState();
}

class _MedicalRecordScreenState extends State<MedicalRecordScreen> {
  late PatientRecordApi _api;
  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _failed = false;
  String? _loadError;
  int _request = 0;
  String _t(String uz, String ru) => widget.isUzbek ? uz : ru;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? PatientRecordApi();
    _load();
  }

  @override
  void didUpdateWidget(covariant MedicalRecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patient.id != widget.patient.id ||
        oldWidget.api != widget.api) {
      _api = widget.api ?? PatientRecordApi();
      _profile = null;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    final id = widget.patient.id;
    setState(() {
      _loading = true;
      _failed = false;
      _loadError = null;
    });
    try {
      final profile = await _api.fetchProfile(id);
      if (!mounted || request != _request || widget.patient.id != id) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _failed = true;
        _loading = false;
        if (error is SessionExpiredException) {
          _profile = null;
          _loadError = _t(
            'Sessiya tugagan. Hisobingizga qayta kiring.',
            'Сессия истекла. Войдите в аккаунт снова.',
          );
        } else if (error is PatientRecordApiException &&
            error.statusCode == 403) {
          _profile = null;
          _loadError = _t(
            'Bu tibbiy kartaga kirishga ruxsat yo‘q',
            'Нет доступа к этой медицинской карте',
          );
        }
      });
    }
  }

  Future<void> _edit(_RecordKind kind) async {
    final patientId = widget.patient.id;
    final risk = _profile?['risk_factors'];
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      backgroundColor: WmaxSurface.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RecordForm(
        kind: kind,
        isUzbek: widget.isUzbek,
        patientName: widget.patient.fullName,
        initial: risk is Map ? Map<String, dynamic>.from(risk) : const {},
        onSave: (values) async {
          switch (kind) {
            case _RecordKind.measurement:
              await _api.addMeasurement(patientId, values);
            case _RecordKind.allergy:
              await _api.addAllergy(patientId, values);
            case _RecordKind.risk:
              await _api.updateRiskFactors(patientId, values);
            case _RecordKind.address:
              await _api.addAddress(patientId, values);
          }
        },
      ),
    );
    if (!mounted || widget.patient.id != patientId || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_t('Ma’lumot saqlandi', 'Данные сохранены'))),
    );
    await _load();
  }

  List<Map<String, dynamic>> _rows(String key) =>
      (_profile?[key] as List? ?? [])
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();

  String _value(dynamic value) =>
      value == null || value.toString().trim().isEmpty ? '—' : value.toString();

  Widget _section(
    String title,
    IconData icon,
    Color tone, {
    required List<Widget> children,
    VoidCallback? onAdd,
    String? action,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: WmaxSurface.decoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Wmax3DIcon.tile(icon, size: 34, color: tone),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: WmaxSurface.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
          if (onAdd != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Wmax3DIcon(Icons.add_rounded, size: 20),
                label: Text(action ?? _t('Qo‘shish', 'Добавить')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _empty() => Text(
    _t('Hali ma’lumot kiritilmagan', 'Данные ещё не внесены'),
    style: const TextStyle(color: WmaxSurface.muted, height: 1.4),
  );

  Widget _entry(String title, String detail) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: WmaxSurface.ink,
          ),
        ),
        if (detail.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              detail,
              style: const TextStyle(color: WmaxSurface.muted, height: 1.4),
            ),
          ),
      ],
    ),
  );

  String _date(dynamic raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '');
    if (d == null) return '';
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')}.${local.year}';
  }

  String _measurement(Map<String, dynamic> row) {
    final parts = <String>[];
    void add(String key, String unit) {
      if (row[key] != null) parts.add('${row[key]} $unit');
    }

    add('height_cm', _t('sm', 'см'));
    add('weight_kg', _t('kg', 'кг'));
    if (row['sbp_mmhg'] != null || row['dbp_mmhg'] != null) {
      parts.add('${_value(row['sbp_mmhg'])}/${_value(row['dbp_mmhg'])} mmHg');
    }
    add('glucose_mmol', 'mmol/L');
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    return Scaffold(
      backgroundColor: WmaxSurface.background,
      appBar: AppBar(
        title: Text(
          _t('Tibbiy karta', 'Медицинская карта'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            height: 1.15,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: WmaxSurface.background,
        scrolledUnderElevation: 0,
      ),
      body: _loading && p == null
          ? Center(
              child: CircularProgressIndicator(
                semanticsLabel: _t('Karta yuklanmoqda', 'Загрузка карты'),
              ),
            )
          : p == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Wmax3DIcon.tile(
                      Icons.cloud_off_rounded,
                      color: WmaxSurface.muted,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _loadError ??
                          _t(
                            'Tibbiy karta yuklanmadi',
                            'Не удалось загрузить медицинскую карту',
                          ),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _load,
                      child: Text(_t('Qayta urinish', 'Повторить')),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                key: const ValueKey('medical-record-list'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_loading) const LinearProgressIndicator(),
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _t(
                          'Yangilanmadi. Oldingi yuklangan ma’lumot ko‘rsatilmoqda.',
                          'Не обновлено. Показаны ранее загруженные данные.',
                        ),
                        style: const TextStyle(color: Color(0xFF9A3412)),
                      ),
                    ),
                  _section(
                    _value(p['full_name'] ?? widget.patient.fullName),
                    Icons.folder_shared_rounded,
                    WmaxSurface.blue,
                    children: [
                      _entry(
                        _t('Shaxsiy ma’lumotlar', 'Личные данные'),
                        [
                          if (p['age'] != null)
                            '${p['age']} ${_t('yosh', 'лет')}',
                          if (p['birth_date'] != null) _date(p['birth_date']),
                          if (p['blood_group'] != null)
                            '${_t('Qon guruhi', 'Группа крови')}: ${p['blood_group']}${p['rh'] == 'pos'
                                ? '+'
                                : p['rh'] == 'neg'
                                ? '−'
                                : ''}',
                          if (p['phone'] != null) '${p['phone']}',
                        ].join(' · '),
                      ),
                    ],
                  ),
                  _section(
                    _t('Tashxislar', 'Диагнозы'),
                    Icons.medical_information_rounded,
                    const Color(0xFF8A70C4),
                    children: [
                      Text(
                        _t(
                          'Klinik xodim kiritgan ma’lumotlar',
                          'Данные, внесённые медицинским работником',
                        ),
                        style: const TextStyle(
                          color: WmaxSurface.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_rows('conditions').isEmpty)
                        (p['diagnosis']?.toString().trim().isNotEmpty == true
                            ? _entry(p['diagnosis'].toString(), '')
                            : _empty()),
                      for (final row in _rows('conditions'))
                        _entry(
                          _value(
                            widget.isUzbek
                                ? row['name_uz']
                                : row['name_ru'] ?? row['name_uz'],
                          ),
                          [
                            if (row['icd10'] != null) row['icd10'].toString(),
                            if (row['severity_note'] != null)
                              row['severity_note'].toString(),
                          ].join(' · '),
                        ),
                    ],
                  ),
                  _section(
                    _t('Dorilar', 'Лекарства'),
                    Icons.medication_rounded,
                    const Color(0xFF26A799),
                    children: [
                      Text(
                        _t(
                          'Retseptlarni klinik xodim boshqaradi',
                          'Назначениями управляет медицинский работник',
                        ),
                        style: const TextStyle(
                          color: WmaxSurface.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (_rows('medications').isEmpty) _empty(),
                      for (final row in _rows('medications'))
                        _entry(
                          _value(row['name']),
                          [
                            row['dose'],
                            row['frequency'],
                            if (row['stopped_at'] != null)
                              _t('To‘xtatilgan', 'Отменено'),
                          ].where((v) => v != null).join(' · '),
                        ),
                    ],
                  ),
                  _section(
                    _t('O‘lchovlar', 'Измерения'),
                    Icons.monitor_weight_rounded,
                    WmaxSurface.blue,
                    onAdd: () => _edit(_RecordKind.measurement),
                    action: _t('O‘lchov kiritish', 'Внести измерение'),
                    children: [
                      if (_rows('measurements').isEmpty) _empty(),
                      for (final row in _rows('measurements'))
                        _entry(
                          _measurement(row),
                          [_date(row['recorded_at']), row['note']]
                              .where(
                                (v) => v != null && v.toString().isNotEmpty,
                              )
                              .join(' · '),
                        ),
                    ],
                  ),
                  _section(
                    _t('Allergiyalar', 'Аллергии'),
                    Icons.shield_rounded,
                    const Color(0xFFE69A35),
                    onAdd: () => _edit(_RecordKind.allergy),
                    action: _t('Allergiya kiritish', 'Внести аллергию'),
                    children: [
                      if (_rows('allergies').isEmpty) _empty(),
                      for (final row in _rows('allergies'))
                        _entry(
                          _value(row['substance']),
                          [row['reaction'], _severity(row['severity'])]
                              .where(
                                (v) => v != null && v.toString().isNotEmpty,
                              )
                              .join(' · '),
                        ),
                    ],
                  ),
                  _section(
                    _t(
                      'Xavf omillari va turmush tarzi',
                      'Факторы риска и образ жизни',
                    ),
                    Icons.accessibility_new_rounded,
                    const Color(0xFF9171CE),
                    onAdd: () => _edit(_RecordKind.risk),
                    action: _t('Ma’lumot kiritish', 'Внести данные'),
                    children: _riskRows(p['risk_factors']),
                  ),
                  _section(
                    _t('Manzillar (Tez yordam)', 'Адреса (Скорая помощь)'),
                    Icons.location_on_rounded,
                    const Color(0xFF26A799),
                    onAdd: () => _edit(_RecordKind.address),
                    action: _t('Manzil kiritish', 'Добавить адрес'),
                    children: [
                      if (_rows('addresses').isEmpty) _empty(),
                      for (final row in _rows('addresses'))
                        _entry(
                          [
                            if (row['is_primary'] == true) '★',
                            row['region'],
                            row['district'],
                            if (row['mahalla'] != null &&
                                row['mahalla'].toString().isNotEmpty)
                              'mahalla: ${row['mahalla']}',
                            row['street'],
                            if (row['house'] != null) 'uy ${row['house']}',
                            if (row['flat'] != null) 'xonadon ${row['flat']}',
                          ]
                              .where(
                                (v) => v != null && v.toString().isNotEmpty,
                              )
                              .join(', '),
                          [
                            if (row['landmark'] != null &&
                                row['landmark'].toString().isNotEmpty)
                              'Mo‘ljal: ${row['landmark']}',
                            if (row['entrance_note'] != null &&
                                row['entrance_note'].toString().isNotEmpty)
                              'Kirish: ${row['entrance_note']}',
                          ].where((v) => v.isNotEmpty).join(' · '),
                        ),
                    ],
                  ),
                  if (_rows('admissions').isNotEmpty)
                    _section(
                      _t('Shifoxona tarixi', 'Госпитализации'),
                      Icons.local_hospital_rounded,
                      WmaxSurface.blue,
                      children: [
                        for (final row in _rows('admissions'))
                          _entry(
                            _value(row['hospital_name']),
                            [
                              _date(row['admitted_at']),
                              row['reason'],
                            ].where((v) => v != null).join(' · '),
                          ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  String _severity(dynamic raw) => switch (raw) {
    'mild' => _t('Yengil', 'Лёгкая'),
    'moderate' => _t('O‘rtacha', 'Умеренная'),
    'severe' => _t('Og‘ir', 'Тяжёлая'),
    'anaphylaxis' => _t('Anafilaksiya', 'Анафилаксия'),
    _ => '',
  };

  List<Widget> _riskRows(dynamic raw) {
    if (raw is! Map) return [_empty()];
    final result = <Widget>[];
    for (final f in _riskFields(widget.isUzbek)) {
      final value = raw[f.key];
      if (value == null) continue;
      result.add(
        _entry(f.label, f.choices[value.toString()] ?? value.toString()),
      );
    }
    return result.isEmpty ? [_empty()] : result;
  }
}

enum _RecordKind { measurement, allergy, risk, address }

class _RiskField {
  final String key;
  final String label;
  final Map<String, String> choices;
  const _RiskField(this.key, this.label, this.choices);
}

List<_RiskField> _riskFields(bool uz) => [
  _RiskField('smoking', uz ? 'Chekish' : 'Курение', {
    'never': uz ? 'Chekmaydi' : 'Никогда',
    'former': uz ? 'Ilgari chekkan' : 'Раньше',
    'current': uz ? 'Chekadi' : 'Курит',
  }),
  _RiskField('alcohol', uz ? 'Alkogol' : 'Алкоголь', {
    'never': uz ? 'Iste’mol qilmaydi' : 'Никогда',
    'occasional': uz ? 'Ba’zan' : 'Иногда',
    'regular': uz ? 'Muntazam' : 'Регулярно',
  }),
  _RiskField(
    'physical_activity',
    uz ? 'Jismoniy faollik' : 'Физическая активность',
    {
      'sedentary': uz ? 'Kam harakatli' : 'Малоподвижная',
      'light': uz ? 'Yengil' : 'Лёгкая',
      'moderate': uz ? 'O‘rtacha' : 'Умеренная',
      'active': uz ? 'Faol' : 'Активная',
    },
  ),
  _RiskField('mobility', uz ? 'Harakatlanish' : 'Подвижность', {
    'independent': uz ? 'Mustaqil' : 'Самостоятельно',
    'assisted': uz ? 'Yordam bilan' : 'С помощью',
    'bedridden': uz ? 'Yotoqda' : 'Постельный режим',
  }),
  for (final item in [
    ('diabetes', uz ? 'Diabet' : 'Диабет'),
    ('hypertension', uz ? 'Gipertoniya' : 'Гипертония'),
    ('ckd', uz ? 'Surunkali buyrak kasalligi' : 'Хроническая болезнь почек'),
    ('lives_alone', uz ? 'Yolg‘iz yashaydi' : 'Живёт один'),
  ])
    _RiskField(item.$1, item.$2, {
      'true': uz ? 'Ha' : 'Да',
      'false': uz ? 'Yo‘q' : 'Нет',
    }),
];

class _RecordForm extends StatefulWidget {
  final _RecordKind kind;
  final bool isUzbek;
  final String patientName;
  final Map<String, dynamic> initial;
  final Future<void> Function(Map<String, dynamic>) onSave;
  const _RecordForm({
    required this.kind,
    required this.isUzbek,
    required this.patientName,
    required this.initial,
    required this.onSave,
  });
  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  final _risk = <String, String?>{};
  String? _severity;
  bool _isPrimaryAddress = true;
  bool _saving = false;
  String? _error;
  String _t(String uz, String ru) => widget.isUzbek ? uz : ru;
  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    for (final f in _riskFields(widget.isUzbek)) {
      final raw = widget.initial[f.key]?.toString();
      _risk[f.key] = f.choices.containsKey(raw) ? raw : null;
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _text(
    String key,
    String label, {
    String? unit,
    bool numeric = false,
    bool integer = false,
    bool required = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      key: ValueKey('medical-field-$key'),
      controller: _controller(key),
      enabled: !_saving,
      maxLines: lines,
      keyboardType: numeric
          ? TextInputType.numberWithOptions(decimal: !integer)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        suffixText: unit,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return _t('To‘ldiring', 'Заполните поле');
        if (numeric && text.isNotEmpty) {
          final parsed = double.tryParse(text.replaceAll(',', '.'));
          if (parsed == null ||
              !parsed.isFinite ||
              parsed <= 0 ||
              (integer && parsed != parsed.roundToDouble())) {
            return _t('Musbat son kiriting', 'Введите положительное число');
          }
        }
        return null;
      },
    ),
  );

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final values = <String, dynamic>{};
    if (widget.kind == _RecordKind.measurement) {
      for (final key in [
        'height_cm',
        'weight_kg',
        'sbp_mmhg',
        'dbp_mmhg',
        'glucose_mmol',
      ]) {
        final raw = _controller(key).text.trim().replaceAll(',', '.');
        if (raw.isNotEmpty) {
          final parsed = double.parse(raw);
          values[key] = key.endsWith('mmhg') ? parsed.toInt() : parsed;
        }
      }
      if (values.isEmpty) {
        setState(
          () => _error = _t(
            'Kamida bitta o‘lchov kiriting',
            'Введите хотя бы одно измерение',
          ),
        );
        return;
      }
      if (values.containsKey('sbp_mmhg') != values.containsKey('dbp_mmhg')) {
        setState(
          () => _error = _t(
            'Qon bosimining ikkala qiymatini kiriting',
            'Введите оба значения давления',
          ),
        );
        return;
      }
      if (values.containsKey('sbp_mmhg') &&
          (values['sbp_mmhg'] as int) <= (values['dbp_mmhg'] as int)) {
        setState(
          () => _error = _t(
            'Yuqori bosim pastki bosimdan katta bo‘lishi kerak',
            'Верхнее давление должно быть больше нижнего',
          ),
        );
        return;
      }
      final note = _controller('note').text.trim();
      if (note.isNotEmpty) values['note'] = note;
      values['source'] = 'patient';
    } else if (widget.kind == _RecordKind.allergy) {
      values['substance'] = _controller('substance').text.trim();
      final reaction = _controller('reaction').text.trim();
      if (reaction.isNotEmpty) values['reaction'] = reaction;
      values['severity'] = _severity;
    } else if (widget.kind == _RecordKind.address) {
      final region = _controller('region').text.trim();
      final district = _controller('district').text.trim();
      if (region.isEmpty || district.isEmpty) {
        setState(
          () => _error = _t(
            'Viloyat va tumanni kiriting',
            'Укажите регион и район',
          ),
        );
        return;
      }
      values['kind'] = 'home';
      values['region'] = region;
      values['district'] = district;
      final mahalla = _controller('mahalla').text.trim();
      if (mahalla.isNotEmpty) values['mahalla'] = mahalla;
      final street = _controller('street').text.trim();
      if (street.isNotEmpty) values['street'] = street;
      final house = _controller('house').text.trim();
      if (house.isNotEmpty) values['house'] = house;
      final flat = _controller('flat').text.trim();
      if (flat.isNotEmpty) values['flat'] = flat;
      final landmark = _controller('landmark').text.trim();
      if (landmark.isNotEmpty) values['landmark'] = landmark;
      final entranceNote = _controller('entrance_note').text.trim();
      if (entranceNote.isNotEmpty) values['entrance_note'] = entranceNote;
      values['is_primary'] = _isPrimaryAddress;
    } else {
      for (final entry in _risk.entries) {
        if (entry.value == null) continue;
        values[entry.key] = entry.value == 'true'
            ? true
            : entry.value == 'false'
            ? false
            : entry.value;
      }
      if (values.isEmpty) {
        setState(
          () => _error = _t(
            'Kamida bitta ma’lumotni tanlang',
            'Укажите хотя бы один фактор',
          ),
        );
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(values);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is SessionExpiredException
            ? _t(
                'Sessiya tugagan. Hisobingizga qayta kiring.',
                'Сессия истекла. Войдите в аккаунт снова.',
              )
            : error is PatientRecordApiException && error.statusCode == 403
            ? _t(
                'Bu ma’lumotni saqlashga ruxsatingiz yo‘q',
                'Нет разрешения на сохранение этих данных',
              )
            : _t(
                'Saqlanmadi. Ma’lumotlar formada qoldi. Qayta urinib ko‘ring.',
                'Не сохранено. Введённые данные оставлены; повторите попытку.',
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.kind) {
      _RecordKind.measurement => _t('O‘lchov kiritish', 'Внести измерение'),
      _RecordKind.allergy => _t('Allergiya kiritish', 'Внести аллергию'),
      _RecordKind.risk => _t(
        'Turmush tarzi va xavf omillari',
        'Образ жизни и факторы риска',
      ),
      _RecordKind.address => _t(
        'Tez yordam manzili kiritish',
        'Внести адрес скорой помощи',
      ),
    };
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: WmaxSurface.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _t('Yopish', 'Закрыть'),
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Wmax3DIcon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Text(
                    widget.patientName,
                    style: const TextStyle(color: WmaxSurface.muted),
                  ),
                  const SizedBox(height: 20),
                  if (widget.kind == _RecordKind.measurement) ...[
                    _text(
                      'height_cm',
                      _t('Bo‘y', 'Рост'),
                      unit: _t('sm', 'см'),
                      numeric: true,
                    ),
                    _text(
                      'weight_kg',
                      _t('Vazn', 'Вес'),
                      unit: _t('kg', 'кг'),
                      numeric: true,
                    ),
                    _text(
                      'sbp_mmhg',
                      _t('Yuqori qon bosimi', 'Верхнее давление'),
                      unit: 'mmHg',
                      numeric: true,
                      integer: true,
                    ),
                    _text(
                      'dbp_mmhg',
                      _t('Pastki qon bosimi', 'Нижнее давление'),
                      unit: 'mmHg',
                      numeric: true,
                      integer: true,
                    ),
                    _text(
                      'glucose_mmol',
                      _t('Qondagi glyukoza', 'Глюкоза крови'),
                      unit: 'mmol/L',
                      numeric: true,
                    ),
                    _text('note', _t('Izoh', 'Примечание'), lines: 2),
                  ],
                  if (widget.kind == _RecordKind.allergy) ...[
                    _text(
                      'substance',
                      _t('Modda yoki dori nomi', 'Вещество или препарат'),
                      required: true,
                    ),
                    _text(
                      'reaction',
                      _t('Kuzatilgan reaksiya', 'Наблюдаемая реакция'),
                      lines: 2,
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: _severity,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _t('Og‘irlik darajasi', 'Степень тяжести'),
                      ),
                      items: [
                        for (final pair in [
                          ('mild', _t('Yengil', 'Лёгкая')),
                          ('moderate', _t('O‘rtacha', 'Умеренная')),
                          ('severe', _t('Og‘ir', 'Тяжёлая')),
                          ('anaphylaxis', _t('Anafilaksiya', 'Анафилаксия')),
                        ])
                          DropdownMenuItem(
                            value: pair.$1,
                            child: Text(pair.$2),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _severity = value),
                      validator: (value) => value == null
                          ? _t('Darajani tanlang', 'Выберите степень')
                          : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (widget.kind == _RecordKind.risk)
                    for (final f in _riskFields(widget.isUzbek))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('medical-risk-${f.key}'),
                          initialValue: _risk[f.key],
                          isExpanded: true,
                          decoration: InputDecoration(
                            label: Text(f.label),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          hint: Text(_t('Ma’lum emas', 'Неизвестно')),
                          items: [
                            for (final option in f.choices.entries)
                              DropdownMenuItem(
                                value: option.key,
                                child: Text(option.value),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _risk[f.key] = value),
                        ),
                      ),
                  if (widget.kind == _RecordKind.address) ...[
                    _text(
                      'region',
                      _t('Viloyat / Shahar', 'Область / Город'),
                      required: true,
                    ),
                    _text(
                      'district',
                      _t('Tuman / Shahar', 'Район / Город'),
                      required: true,
                    ),
                    _text(
                      'mahalla',
                      _t('Mahalla', 'Махалля'),
                    ),
                    _text(
                      'street',
                      _t('Ko‘cha', 'Улица'),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _text('house', _t('Uy', 'Дом')),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _text('flat', _t('Xonadon', 'Кв.')),
                        ),
                      ],
                    ),
                    _text(
                      'landmark',
                      _t('Mo‘ljal (Landmark)', 'Ориентир'),
                    ),
                    _text(
                      'entrance_note',
                      _t('Kirish / domofon kodi / etaj', 'Подъезд, код домофона, этаж'),
                    ),
                    SwitchListTile.adaptive(
                      title: Text(
                        _t('Asosiy manzil (SOS uchun)', 'Основной адрес (для SOS)'),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        _t(
                          'Tez yordam brigadasi ushbu manzilga yo‘naltiriladi',
                          'Бригада скорой помощи будет направлена по этому адресу',
                        ),
                        style: const TextStyle(fontSize: 12, color: WmaxSurface.muted),
                      ),
                      value: _isPrimaryAddress,
                      onChanged: _saving
                          ? null
                          : (val) => setState(() => _isPrimaryAddress = val),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFBE123C)),
                        ),
                      ),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('medical-save'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Wmax3DIcon(Icons.save_rounded, size: 20),
                    label: Text(_t('Saqlash', 'Сохранить')),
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
