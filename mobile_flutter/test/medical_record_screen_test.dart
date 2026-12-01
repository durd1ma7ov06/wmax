import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/api/patient_record_api.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/medical_record_screen.dart';

final _capture = GlobalKey();

Future<void> _preview(WidgetTester tester, String name) async {
  final dir = Platform.environment['WMAX_UI_PREVIEW_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary =
        _capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final picture = await boundary.toImage(pixelRatio: 2);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    await Directory(dir).create(recursive: true);
    await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    picture.dispose();
  });
}

class _FakeRecords extends PatientRecordApi {
  int loads = 0;
  int writes = 0;
  bool denySave = false;
  bool denyRead = false;
  Map<String, dynamic>? measurement;
  Map<String, dynamic>? risk;
  final profile = <String, dynamic>{
    'id': 'synthetic-record',
    'full_name': 'Synthetic Bemor',
    'age': 60,
    'conditions': [
      {
        'name_uz': 'Klinik xodim kiritgan tashxis',
        'name_ru': 'Диагноз медицинского работника',
        'icd10': 'SYNTHETIC',
      },
    ],
    'medications': [
      {
        'name': 'Synthetic prescription',
        'dose': 'Recorded dose',
        'frequency': 'Recorded schedule',
      },
    ],
    'allergies': <Map<String, dynamic>>[],
    'measurements': <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> fetchProfile(String patientId) async {
    loads++;
    if (denyRead) {
      throw PatientRecordApiException(statusCode: 403, message: 'denied');
    }
    return {...profile};
  }

  @override
  Future<void> addMeasurement(
    String patientId,
    Map<String, dynamic> values,
  ) async {
    writes++;
    if (denySave) {
      throw PatientRecordApiException(statusCode: 403, message: 'denied');
    }
    measurement = {...values};
    profile['measurements'] = [
      {...values, 'recorded_at': '2026-11-09T10:00:00Z'},
    ];
  }

  @override
  Future<void> addAllergy(String patientId, Map<String, dynamic> values) async {
    writes++;
    profile['allergies'] = [
      {...values},
    ];
  }

  Map<String, dynamic>? address;

  @override
  Future<void> updateRiskFactors(
    String patientId,
    Map<String, dynamic> values,
  ) async {
    writes++;
    risk = {...values};
    profile['risk_factors'] = {...values};
  }

  @override
  Future<void> addAddress(String patientId, Map<String, dynamic> values) async {
    writes++;
    address = {...values};
    profile['addresses'] = [
      {...values, 'id': 'synthetic-addr-1'},
    ];
  }
}

PatientSummary _patient() => PatientSummary(
  id: 'synthetic-record',
  fullName: 'Synthetic Bemor',
  relationship: 'Oila',
  accessToken: '',
  level: AlertLevel.noData,
  diagnosis: '',
  age: 60,
);

Future<void> _show(
  WidgetTester tester,
  _FakeRecords api, {
  bool uz = true,
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _capture,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: MedicalRecordScreen(patient: _patient(), isUzbek: uz, api: api),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openMeasurement(WidgetTester tester) async {
  final add = find.text('O‘lchov kiritish');
  await tester.scrollUntilVisible(
    add,
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(add);
  await tester.pumpAndSettle();
  await tester.tap(add);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  final save = find.byKey(const ValueKey('medical-save'));
  final scrollable = find.byType(SingleChildScrollView).last;
  await tester.drag(scrollable, const Offset(0, -300), warnIfMissed: false);
  await tester.pumpAndSettle();
  await tester.ensureVisible(save);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final font = Platform.environment['WMAX_UI_PREVIEW_FONT'];
    if (font == null) return;
    final regular = FontLoader('Roboto');
    regular.addFont(
      Future.value(ByteData.sublistView(File(font).readAsBytesSync())),
    );
    await regular.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets(
    'clinical record remains read-only and readable on a small Russian phone',
    (tester) async {
      final api = _FakeRecords();
      await _show(tester, api, uz: false, scale: 1.3);
      await _preview(tester, 'medical-record-ru');
      await tester.scrollUntilVisible(
        find.text('Диагноз медицинского работника'),
        100,
      );
      expect(find.text('Диагноз медицинского работника'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Synthetic prescription'), 100);
      expect(find.text('Synthetic prescription'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Факторы риска и образ жизни'),
        160,
      );
      expect(api.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'measurement validates, persists through API and reloads saved data',
    (tester) async {
      final api = _FakeRecords();
      await _show(tester, api);
      await _openMeasurement(tester);
      await _save(tester);
      expect(api.writes, 0);
      expect(find.text('Kamida bitta o‘lchov kiriting'), findsOneWidget);
      final weight = find.byKey(const ValueKey('medical-field-weight_kg'));
      await tester.ensureVisible(weight);
      await tester.enterText(weight, '74,5');
      await _save(tester);
      expect(api.measurement?['weight_kg'], 74.5);
      expect(api.measurement?['source'], 'patient');
      expect(api.loads, 2);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.scrollUntilVisible(find.text('74.5 kg'), 120);
      expect(find.text('74.5 kg'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'denied save leaves entered values for retry and never claims success',
    (tester) async {
      final api = _FakeRecords()..denySave = true;
      await _show(tester, api);
      await _openMeasurement(tester);
      final weight = find.byKey(const ValueKey('medical-field-weight_kg'));
      await tester.enterText(weight, '72');
      await _save(tester);
      expect(
        find.text('Bu ma’lumotni saqlashga ruxsatingiz yo‘q'),
        findsOneWidget,
      );
      expect(tester.widget<TextFormField>(weight).controller!.text, '72');
      expect(find.text('Ma’lumot saqlandi'), findsNothing);
      expect(api.loads, 1);
      api.denySave = false;
      await _save(tester);
      expect(api.measurement?['weight_kg'], 72);
      expect(api.loads, 2);
    },
  );

  testWidgets(
    'unspecified risk factors are omitted instead of becoming false',
    (tester) async {
      final api = _FakeRecords();
      await _show(tester, api);
      final add = find.text('Ma’lumot kiritish');
      await tester.scrollUntilVisible(add, 180);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('medical-risk-smoking')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chekmaydi').last);
      await tester.pumpAndSettle();
      await _save(tester);
      expect(api.risk, {'smoking': 'never'});
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('partial blood pressure stays local and form fits keyboard', (
    tester,
  ) async {
    final api = _FakeRecords();
    await _show(tester, api, scale: 1.3);
    await _openMeasurement(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    final upper = find.byKey(const ValueKey('medical-field-sbp_mmhg'));
    await tester.ensureVisible(upper);
    await tester.enterText(upper, '128');
    await _save(tester);
    expect(api.writes, 0);
    expect(
      find.text('Qon bosimining ikkala qiymatini kiriting'),
      findsOneWidget,
    );
    final lower = find.byKey(const ValueKey('medical-field-dbp_mmhg'));
    await tester.ensureVisible(lower);
    await tester.enterText(lower, '82');
    await _save(tester);
    expect(api.measurement?['sbp_mmhg'], 128);
    expect(api.measurement?['dbp_mmhg'], 82);
    expect(tester.takeException(), isNull);
  });

  testWidgets('allergy requires substance and explicit severity before save', (
    tester,
  ) async {
    final api = _FakeRecords();
    await _show(tester, api);
    final add = find.text('Allergiya kiritish');
    await tester.scrollUntilVisible(add, 180);
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await _save(tester);
    expect(api.writes, 0);
    final substance = find.byKey(const ValueKey('medical-field-substance'));
    await tester.ensureVisible(substance);
    await tester.enterText(substance, 'Synthetic substance');
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yengil').last);
    await tester.pumpAndSettle();
    await _save(tester);
    expect(api.writes, 1);
    expect(api.profile['allergies'], [
      {'substance': 'Synthetic substance', 'severity': 'mild'},
    ]);
    expect(api.loads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('denied medical record has explicit access feedback', (
    tester,
  ) async {
    await _show(tester, _FakeRecords()..denyRead = true);
    expect(find.text('Bu tibbiy kartaga kirishga ruxsat yo‘q'), findsOneWidget);
    expect(find.text('O‘lchov kiritish'), findsNothing);
  });

  testWidgets('address form validates and persists emergency address', (
    tester,
  ) async {
    final api = _FakeRecords();
    await _show(tester, api);
    final button = find.text('Manzil kiritish');
    await tester.scrollUntilVisible(button, 240);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    final regionField = find.byKey(const ValueKey('medical-field-region'));
    final districtField = find.byKey(const ValueKey('medical-field-district'));
    final streetField = find.byKey(const ValueKey('medical-field-street'));
    final landmarkField = find.byKey(const ValueKey('medical-field-landmark'));

    await tester.ensureVisible(regionField);
    await tester.enterText(regionField, 'Toshkent');
    await tester.ensureVisible(districtField);
    await tester.enterText(districtField, 'Chilonzor');
    await tester.ensureVisible(streetField);
    await tester.enterText(streetField, 'Muqimiy 42');
    await tester.ensureVisible(landmarkField);
    await tester.enterText(landmarkField, 'Novza metro');

    await _save(tester);
    expect(api.writes, 1);
    expect(api.address?['region'], 'Toshkent');
    expect(api.address?['district'], 'Chilonzor');
    expect(api.address?['street'], 'Muqimiy 42');
    expect(api.address?['landmark'], 'Novza metro');
    expect(api.address?['is_primary'], isTrue);
    expect(api.loads, 2);
    expect(tester.takeException(), isNull);
  });
}
