import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/dashboard_screen.dart';
import 'package:mobile_flutter/screens/health_device_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('caregiver pairs this phone from the devices tab', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    String? storedToken;
    const channel = MethodChannel('wmax/native_health');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'readDeviceCredential':
              return storedToken;
            case 'getHealthPlatformStatus':
              return {'wear_os_device': false};
            case 'getHealthDataPermissionStatus':
              return {'granted': <String>[]};
            case 'getWearDataLayerQueue':
              return <String>[];
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    tester.view.physicalSize = const Size(1800, 2700);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    // The monitoring tab's rows overflow with the wide test font; this test
    // is about the devices tab.
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('RenderFlex overflowed')) return;
      previousOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousOnError);

    await tester.pumpWidget(
      MaterialApp(
        home: CaregiverMainDashboard(
          isUzbek: true,
          initialPatients: [
            PatientSummary(
              id: 'p1',
              fullName: 'Test Bemor',
              relationship: 'Ota',
              accessToken: '',
              level: AlertLevel.noData,
              diagnosis: '',
              age: 70,
            ),
          ],
          onToggleLang: () {},
          onSelectLang: (_) {},
          onLogout: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const ValueKey('nav-3')));
    await tester.pumpAndSettle();
    final devices = find.byKey(const ValueKey('account-devices'));
    await tester.ensureVisible(devices);
    await tester.tap(devices);
    await tester.pumpAndSettle();
    expect(find.text("Bu telefon bog'lanmagan"), findsOneWidget);

    final button = find.byKey(const ValueKey('phone-pairing-button'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(HealthDeviceScreen), findsOneWidget);

    // Pairing saved a token; going back shows the phone as paired.
    storedToken = 'device-token';
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text("Bu telefon bog'langan"), findsOneWidget);

    // Stop the dashboard's refresh timers.
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'phone page waits for saved credentials and cancels rebind safely',
    (tester) async {
      final credential = Completer<String?>();
      final permission = Completer<Map<String, dynamic>>();
      var saves = 0;
      const channel = MethodChannel('wmax/native_health');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'readDeviceCredential') return credential.future;
            if (call.method == 'requestHealthDataPermissions') {
              return permission.future;
            }
            if (call.method == 'saveDeviceCredential' ||
                call.method == 'clearDeviceCredential') {
              saves++;
            }
            if (call.method == 'getWearDataLayerQueue') return <String>[];
            if (call.method == 'getHealthPlatformStatus') {
              return {'health_connect_available': true};
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      await tester.pumpWidget(
        const MaterialApp(home: HealthDeviceScreen(isUzbek: true)),
      );
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      credential.complete('synthetic-device-token');
      await tester.pumpAndSettle();
      expect(find.text('Bu telefon'), findsOneWidget);
      expect(find.text('Telefon bog‘langan'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('phone-rebind')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.ensureVisible(
        find.byKey(const ValueKey('cancel-phone-rebind')),
      );
      await tester.tap(find.byKey(const ValueKey('cancel-phone-rebind')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Telefon bog‘langan'), findsOneWidget);
      expect(saves, 0);
      await tester.tap(find.byKey(const ValueKey('phone-sync-submit')));
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('phone-rebind')))
            .onPressed,
        isNull,
      );
      permission.complete({'all_granted': false});
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('phone-rebind')))
            .onPressed,
        isNotNull,
      );
      expect(saves, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('blank phone enrollment stays local with focused field errors', (
    tester,
  ) async {
    const channel = MethodChannel('wmax/native_health');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getHealthPlatformStatus') {
            return {'wear_os_device': false};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(
      const MaterialApp(home: HealthDeviceScreen(isUzbek: true)),
    );
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('phone-enroll-submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Qurilma ID ni kiriting'), findsOneWidget);
    expect(find.text('Kodni kiriting'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byType(TextField).first)
          .focusNode!
          .hasFocus,
      isTrue,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
