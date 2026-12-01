import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/screens/account_permissions_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('wmax/native_health');
  late Map<String, dynamic> platform;
  late List<String> grants;
  late List<String> calls;
  late bool failStatus;

  setUp(() {
    platform = {'health_connect_available': true, 'healthkit_available': false};
    grants = [
      'android.permission.health.READ_HEART_RATE',
      'android.permission.health.READ_STEPS',
    ];
    calls = [];
    failStatus = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'getHealthPlatformStatus':
              if (failStatus) {
                throw PlatformException(code: 'synthetic-offline');
              }
              return platform;
            case 'getHealthDataPermissionStatus':
              return {'granted': grants};
            case 'openHealthConnectSettings':
              return true;
            default:
              throw StateError(
                'Unexpected native operation in read-only permission screen',
              );
          }
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> show(
    WidgetTester tester, {
    bool uz = true,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: AccountPermissionsScreen(isUzbek: uz),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'reads actual Android grants and settings opens only after a tap',
    (tester) async {
      grants.add('android.permission.health.READ_UNKNOWN_FUTURE_CATEGORY');
      await show(tester);
      expect(find.text('Puls'), findsOneWidget);
      expect(find.text('Qadamlar'), findsOneWidget);
      expect(find.text('Boshqa ruxsatlar: 1'), findsOneWidget);
      expect(find.textContaining('READ_'), findsNothing);
      expect(calls, isNot(contains('requestHealthDataPermissions')));
      expect(calls, isNot(contains('openHealthConnectSettings')));
      final manage = find.byKey(const ValueKey('manage-health-permissions'));
      await tester.scrollUntilVisible(manage, 50);
      await tester.pumpAndSettle();
      await tester.tap(manage);
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c == 'openHealthConnectSettings'),
        hasLength(1),
      );
      expect(calls, isNot(contains('requestHealthDataPermissions')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'resume replaces old permissions with newly reported native grants',
    (tester) async {
      await show(tester);
      expect(find.text('Puls'), findsOneWidget);
      grants = ['android.permission.health.READ_SLEEP'];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Puls'), findsNothing);
      expect(find.text('Qadamlar'), findsNothing);
      expect(find.text('Uyqu'), findsOneWidget);
      expect(
        calls.where((c) => c == 'getHealthPlatformStatus').length,
        greaterThanOrEqualTo(2),
      );
      expect(calls, isNot(contains('requestHealthDataPermissions')));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'iOS does not infer denied grants or expose unsupported settings action',
    (tester) async {
      platform = {
        'health_platform': 'healthkit',
        'healthkit_available': true,
        'health_connect_available': false,
      };
      grants = [];
      await show(tester, uz: false, scale: 1.3);
      expect(find.text('Apple Health'), findsOneWidget);
      expect(find.textContaining('Apple Health не раскрывает'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('manage-health-permissions')),
        findsNothing,
      );
      expect(find.textContaining('запрещ'), findsNothing);
      expect(calls, isNot(contains('openHealthConnectSettings')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing native availability is unknown and has no fabricated granted state',
    (tester) async {
      platform = {};
      grants = [];
      await show(tester);
      expect(
        find.text('Platforma holati haqida ma’lumot yo‘q'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Ruxsat berilgan toifalar'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('manage-health-permissions')),
        findsNothing,
      );
      expect(calls, isNot(contains('requestHealthDataPermissions')));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('native failure has retry and no stale grants', (tester) async {
    await show(tester);
    failStatus = true;
    await tester.tap(find.byKey(const ValueKey('permissions-refresh')));
    await tester.pumpAndSettle();
    expect(find.text('Ruxsatlar holatini tekshirib bo‘lmadi.'), findsOneWidget);
    expect(find.text('Puls'), findsNothing);
    expect(
      find.byKey(const ValueKey('manage-health-permissions')),
      findsNothing,
    );
    failStatus = false;
    grants = ['android.permission.health.READ_WEIGHT'];
    await tester.tap(find.text('Qayta urinish'));
    await tester.pumpAndSettle();
    expect(find.text('Vazn'), findsOneWidget);
    expect(find.text('Tana yog‘i ulushi'), findsNothing);
    expect(calls, isNot(contains('requestHealthDataPermissions')));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
