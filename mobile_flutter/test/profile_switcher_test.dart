import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/services/session_service.dart';
import 'package:mobile_flutter/screens/dashboard_screen.dart';

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('3D Persona Pill and Profile Switcher bottom sheet workflow', (
    WidgetTester tester,
  ) async {
    final patientSelf = PatientSummary(
      id: 'patient-self-1',
      fullName: 'Jasur Yusupov',
      relationship: "O'zi",
      isSelf: true,
      accessToken: 'token-self',
      level: AlertLevel.green,
      diagnosis: 'Profilaktika',
      age: 28,
      lastReadingAt: DateTime(2026, 11, 9, 14, 30),
    );

    final patientFather = PatientSummary(
      id: 'patient-relative-2',
      fullName: 'Rustam Yusupov',
      relationship: 'Otam',
      isSelf: false,
      accessToken: 'token-father',
      level: AlertLevel.amber,
      diagnosis: 'Arterial gipertoniya',
      age: 68,
      lastReadingAt: DateTime(2026, 11, 9, 14, 25),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
        home: CaregiverMainDashboard(
          isUzbek: true,
          initialPatients: [patientSelf, patientFather],
          onToggleLang: () {},
          onLogout: () {},
        ),
      ),
    );
    await _settle(tester);

    // 1. Verify Persona Pill is visible with self details
    final personaPill = find.byKey(const ValueKey('persona-pill'));
    expect(personaPill, findsOneWidget);
    expect(find.textContaining('Jasur'), findsWidgets);
    expect(find.text("O'zim"), findsWidgets);

    // 2. Tap Persona Pill to open 3D Profile Switcher BottomSheet
    await tester.tap(personaPill);
    await _settle(tester);

    // 3. Verify BottomSheet modal content
    expect(find.text('Kuzatilayotgan profilni tanlang'), findsOneWidget);
    expect(find.text('Jasur Yusupov'), findsWidgets);
    expect(find.text('Rustam Yusupov'), findsOneWidget);
    expect(find.text("Faol"), findsOneWidget);
    expect(
      find.byKey(const ValueKey('add-family-member-button')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('pair-my-watch-button')), findsNothing);
    expect(find.text('Ulash tartibi'), findsOneWidget);

    // 4. Select father profile
    final fatherItem = find.byKey(
      const ValueKey('profile-switch-item-patient-relative-2'),
    );
    expect(fatherItem, findsOneWidget);
    await tester.tap(fatherItem);
    await _settle(tester);

    // 5. Verify BottomSheet closed and Persona Pill updated to father
    expect(find.text('Kuzatilayotgan profilni tanlang'), findsNothing);
    expect(find.textContaining('Rustam'), findsWidgets);
    expect(find.text('Otam'), findsWidgets);

    // 6. Verify SessionService has updated active patient ID and Name
    final activeId = await SessionService.getActivePatientId();
    final activeName = await SessionService.getActivePatientName();
    expect(activeId, 'patient-relative-2');
    expect(activeName, 'Rustam Yusupov');
  });
  for (final height in [480.0, 568.0]) {
    testWidgets(
      'profile chooser fits Russian screen $height and long relationship',
      (tester) async {
        tester.view.physicalSize = Size(320, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final patient = PatientSummary(
          id: 'synthetic-long-name',
          fullName: 'Александра Константиновна Абдурахманова',
          relationship: 'Близкий родственник семьи',
          isSelf: false,
          accessToken: '',
          level: AlertLevel.noData,
          diagnosis: '',
          age: 68,
        );
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: CaregiverMainDashboard(
              isUzbek: false,
              initialPatients: [patient],
              onToggleLang: () {},
              onLogout: () {},
            ),
          ),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('persona-pill')));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('profile-switch-item-synthetic-long-name')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('add-family-member-button')),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Добавить члена семьи'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
