import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/models/health_summary.dart';
import 'package:mobile_flutter/screens/health_screen.dart';
import 'package:mobile_flutter/screens/health_device_screen.dart';
import 'package:mobile_flutter/widgets/vitals_card.dart';
import 'package:mobile_flutter/screens/dashboard_screen.dart';
import 'package:mobile_flutter/widgets/wmax_3d_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final capture = GlobalKey();
  const channel = MethodChannel('wmax/native_health');

  setUpAll(() async {
    final font = Platform.environment['WMAX_UI_PREVIEW_FONT'];
    if (font != null) {
      final regular = FontLoader('Roboto');
      regular.addFont(
        Future.value(ByteData.sublistView(File(font).readAsBytesSync())),
      );
      await regular.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            'getHealthPlatformStatus' => {'wear_os_device': false},
            'getWearDataLayerQueue' => <String>[],
            'getHealthDataPermissionStatus' => {'granted': <String>[]},
            _ => null,
          };
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  Future<void> save(WidgetTester tester, String name) async {
    final directory = Platform.environment['WMAX_UI_PREVIEW_DIR'];
    if (directory == null) return;
    await tester.runAsync(() async {
      final boundary =
          capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final picture = await boundary.toImage(pixelRatio: 2);
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      picture.dispose();
    });
  }

  for (final config in [
    (390.0, 844.0, true, 1.0),
    (320.0, 740.0, false, 1.3),
  ]) {
    testWidgets('five 3D navigation items fit ${config.$1} ${config.$3}', (
      tester,
    ) async {
      tester.view.physicalSize = Size(config.$1, config.$2);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(config.$4)),
            child: child!,
          ),
          home: RepaintBoundary(
            key: capture,
            child: CaregiverMainDashboard(
              isUzbek: config.$3,
              initialPatients: [
                PatientSummary(
                  id: 'synthetic',
                  fullName: 'Test Bemor',
                  relationship: 'Ota',
                  accessToken: '',
                  level: AlertLevel.noData,
                  diagnosis: '',
                  age: 70,
                ),
              ],
              onToggleLang: () {},
              onLogout: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Wmax3DIcon), findsWidgets);
      expect(tester.takeException(), isNull);
      for (var index = 0; index < 4; index++) {
        final item = find.byKey(ValueKey('nav-$index'));
        expect(item, findsOneWidget);
        expect(tester.getRect(item).bottom, lessThanOrEqualTo(config.$2));
        await tester.tap(item);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await save(
          tester,
          '${config.$3 ? '' : 'ru-'}${['monitoring', 'health-empty', 'assistant', 'profile'][index]}',
        );
      }
      // Notifications belong to the selected patient, outside account settings.
      expect(find.byKey(const ValueKey('appbar-alerts')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('nav-0')));
      await tester.pumpAndSettle();
      final alertsItem = find.byKey(const ValueKey('appbar-alerts'));
      expect(alertsItem, findsOneWidget);
      await tester.tap(alertsItem);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
  for (final config in [
    (390.0, 844.0, true, 1.0),
    (320.0, 740.0, false, 1.3),
  ]) {
    testWidgets(
      '3D health cards preserve measured and missing values ${config.$1}',
      (tester) async {
        tester.view.physicalSize = Size(config.$1, config.$2);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final now = DateTime.now();
        VitalSummary vital(double value) => VitalSummary(
          latest: MetricPoint(
            value: value,
            at: now,
            source: 'wear_health_services',
          ),
          samplesN: 21,
          daily: List.generate(
            7,
            (i) => DailyVital(
              day: now.subtract(Duration(days: 6 - i)),
              avg: value,
              min: value - 2,
              max: value + 2,
              n: 3,
            ),
          ),
        );
        final summary = HealthSummaryData(
          windowDays: 7,
          freshness: 'fresh',
          lastSampleAt: now,
          metrics: {
            'heart_rate_bpm': vital(72),
            'heart_rate_variability_rmssd_ms': vital(38),
            'oxygen_saturation_pct': vital(96),
          },
          activityDaily: [
            DailyActivity(
              day: now,
              steps: 3200,
              distanceM: 2100,
              activeKcal: 140,
              floors: 3,
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(config.$4)),
              child: child!,
            ),
            home: RepaintBoundary(
              key: capture,
              child: Scaffold(
                appBar: AppBar(title: const Text('Salomatlik')),
                body: HealthScreen(
                  isUzbek: config.$3,
                  patient: PatientSummary(
                    id: 'synthetic',
                    fullName: 'Test Bemor',
                    relationship: 'Ota',
                    accessToken: '',
                    level: AlertLevel.noData,
                    diagnosis: '',
                    age: 70,
                  ),
                  loader: (_, _) async => summary,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('72'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('72'), findsOneWidget);
        expect(find.text('96'), findsOneWidget);
        expect(find.byType(Wmax3DIcon), findsWidgets);
        expect(tester.takeException(), isNull);
        await save(tester, '${config.$3 ? '' : 'ru-'}health-measurements');
        // Details must remain usable on a short viewport with large text.
        await tester.tap(find.byKey(const Key('vital-hr')));
        await tester.pumpAndSettle();
        tester.view.physicalSize = Size(config.$1, 420);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(SingleChildScrollView),
          ),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.byType(BottomSheet)).bottom,
          lessThanOrEqualTo(420),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets('pairing form fits a small Russian phone with keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
        home: RepaintBoundary(
          key: capture,
          child: const HealthDeviceScreen(isUzbek: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await save(tester, 'pairing');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'missing metric has a neutral status instead of a green health cue',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 180,
                height: 150,
                child: MetricCard(
                  title: 'Puls',
                  value: '--',
                  unit: 'bpm',
                  icon: Icons.favorite_rounded,
                  color: Colors.red,
                  status: 'Ma’lumot yo‘q',
                  isAlert: false,
                ),
              ),
            ),
          ),
        ),
      );
      final status = tester.widget<Text>(find.text('Ma’lumot yo‘q'));
      expect(status.style!.color, const Color(0xFF64748B));
      expect(tester.takeException(), isNull);
    },
  );
}
