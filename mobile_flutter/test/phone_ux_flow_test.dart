import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/dashboard_screen.dart';
import 'package:mobile_flutter/screens/patient_assistant_screen.dart';
import 'package:mobile_flutter/widgets/language_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

PatientSummary person(String id) => PatientSummary(
  id: id,
  fullName: 'Synthetic $id',
  relationship: 'Oila',
  accessToken: '',
  level: AlertLevel.noData,
  diagnosis: '',
  age: 60,
);

RelativePatientView reading(String id, int pulse) =>
    RelativePatientView.fromJson({
      'patient_id': id,
      'patient_name': 'Synthetic $id',
      'level': 'no_data',
      'vitals': {'hr': pulse},
      'doctor_contact': {'name': 'Clinic $id', 'phone': ''},
    });

Future<void> settleStep(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump();
}

void main() {
  const channel = MethodChannel('wmax/native_health');
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => switch (call.method) {
            'getHealthPlatformStatus' => {'wear_os_device': false},
            'getWearDataLayerQueue' => <String>[],
            _ => null,
          },
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('account settings remain reachable without a linked patient', (
    tester,
  ) async {
    var loggedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: CaregiverMainDashboard(
          isUzbek: true,
          initialPatients: const [],
          onToggleLang: () {},
          onLogout: () => loggedOut = true,
        ),
      ),
    );
    await settleStep(tester);
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await settleStep(tester);
    expect(find.byKey(const ValueKey('persona-pill')), findsNothing);
    expect(find.byKey(const ValueKey('appbar-alerts')), findsNothing);
    expect(find.byType(LanguageSelectorBadge), findsOneWidget);
    final logout = find.text('Tizimdan chiqish');
    await tester.ensureVisible(logout);
    await tester.tap(logout);
    await settleStep(tester);
    expect(loggedOut, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('patient actions and account settings have one clear home', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CaregiverMainDashboard(
          isUzbek: true,
          initialPatients: [person('a')],
          onToggleLang: () {},
          onLogout: () {},
          patientViewLoader:
              ({
                required patientAccessToken,
                required patientId,
                required patientName,
              }) async => reading(patientId, 91),
        ),
      ),
    );
    await settleStep(tester);
    expect(find.byType(LanguageSelectorBadge), findsNothing);
    expect(find.byKey(const ValueKey('patient-sos')), findsOneWidget);
    expect(find.text('TEZKOR SOS'), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('all-health-metrics')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('all-health-metrics')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('persona-pill')));
    await settleStep(tester);
    expect(find.byKey(const ValueKey('pair-my-watch-button')), findsNothing);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await settleStep(tester);
    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await settleStep(tester);
    expect(find.byType(PatientAssistantScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-pairing-button')), findsNothing);
    expect(find.text('Yangilash'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await settleStep(tester);
    expect(find.byType(LanguageSelectorBadge), findsOneWidget);
    expect(find.byKey(const ValueKey('account-devices')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-permissions')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient-sos')), findsNothing);
    expect(find.byKey(const ValueKey('persona-pill')), findsNothing);
    expect(find.byKey(const ValueKey('patient-refresh')), findsNothing);
    expect(find.byKey(const ValueKey('patient-clinic-contact')), findsNothing);
    expect(find.byKey(const ValueKey('appbar-alerts')), findsNothing);
    expect(find.text('Qarovchi'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'late response from previous patient cannot replace selected data',
    (tester) async {
      final pending = <String, List<Completer<RelativePatientView>>>{};
      await tester.pumpWidget(
        MaterialApp(
          home: CaregiverMainDashboard(
            isUzbek: true,
            initialPatients: [person('a'), person('b')],
            onToggleLang: () {},
            onLogout: () {},
            patientViewLoader:
                ({
                  required patientAccessToken,
                  required patientId,
                  required patientName,
                }) {
                  final completer = Completer<RelativePatientView>();
                  pending.putIfAbsent(patientId, () => []).add(completer);
                  return completer.future;
                },
          ),
        ),
      );
      await settleStep(tester);
      pending['a']!.first.complete(reading('a', 91));
      await settleStep(tester);
      expect(find.text('91'), findsOneWidget);
      await tester.fling(
        find.byType(RefreshIndicator),
        const Offset(0, 300),
        1000,
      );
      await settleStep(tester);
      expect(pending['a'], hasLength(2));
      await tester.tap(find.byKey(const ValueKey('persona-pill')));
      await settleStep(tester);
      await tester.tap(find.byKey(const ValueKey('profile-switch-item-b')));
      await settleStep(tester);
      expect(find.text('91'), findsNothing);
      pending['b']!.first.complete(reading('b', 87));
      await settleStep(tester);
      expect(find.text('87'), findsOneWidget);
      pending['a']!.last.complete(reading('a', 111));
      await settleStep(tester);
      expect(find.text('87'), findsOneWidget);
      expect(find.text('111'), findsNothing);
      final ex = tester.takeException();
    if (ex != null) {
      debugPrint('OVERFLOW EXCEPTION DETAILS: $ex');
      if (ex is FlutterError) {
        for (final d in ex.diagnostics) {
          // ignore: avoid_print
          print('DIAGNOSTIC: ${d.toString()}');
        }
      }
    }
    expect(ex, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
