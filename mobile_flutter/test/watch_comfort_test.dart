import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/screens/watch_runtime_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('wmax/native_health');
  late bool active;
  late List<String> calls;
  late Map<String, dynamic> capabilities;
  Future<Map<String, dynamic>> Function()? readStatus;

  Map<String, dynamic> status() => {
    'wear_os_device': true,
    'battery_pct': 80,
    'heart_rate_permission': true,
    'spot_measurement_active': active,
    'measurement_state': active ? 'measuring' : 'idle',
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    active = false;
    calls = [];
    capabilities = {};
    readStatus = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'getHealthPlatformStatus':
              return readStatus == null ? status() : await readStatus!();
            case 'getWearExerciseStatus':
              return {'active': false};
            case 'getWearHealthCapabilities':
              return capabilities;
            case 'readDeviceCredential':
              return 'synthetic-device-token';
            case 'getWearDataLayerQueue':
              return <String>[];
            case 'startWearSpotMeasurement':
              active = true;
              return true;
            case 'stopWearSpotMeasurement':
              active = false;
              return true;
            default:
              return null;
          }
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> showWatch(
    WidgetTester tester, {
    bool uzbek = true,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(450, 450);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: WatchRuntimeScreen(isUzbek: uzbek),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('active spot check stops instead of starting again', (
    tester,
  ) async {
    active = true;
    await showWatch(tester);
    await tester.tap(find.byKey(const ValueKey('measure-pulse')));
    await tester.pump();
    await tester.pump();
    expect(calls.where((c) => c == 'stopWearSpotMeasurement'), hasLength(1));
    expect(calls, isNot(contains('startWearSpotMeasurement')));
    expect(find.byTooltip('O‘lchash'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an old in-flight read cannot undo the new spot session', (
    tester,
  ) async {
    await showWatch(tester);
    final oldRead = Completer<Map<String, dynamic>>();
    final oldStatus = status();
    readStatus = () => oldRead.future;
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(const ValueKey('measure-pulse')));
    await tester.pump();
    readStatus = null;
    oldRead.complete(oldStatus);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('To‘xtatish'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('measure-pulse')));
    await tester.pump();
    expect(calls.where((c) => c == 'startWearSpotMeasurement'), hasLength(1));
    expect(calls.where((c) => c == 'stopWearSpotMeasurement'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  for (final uzbek in [true, false]) {
    testWidgets(
      'small watch, large text: visible SOS cancel after scrolling ($uzbek)',
      (tester) async {
        await showWatch(tester, uzbek: uzbek, textScale: 1.5);
        final sos = find.text('SOS');
        expect(tester.getRect(sos).bottom, lessThanOrEqualTo(225));
        await tester.tap(sos);
        await tester.pump();
        await tester.drag(
          find.byKey(const ValueKey('watch-scroll')),
          const Offset(0, -350),
        );
        await tester.pump(const Duration(milliseconds: 200));
        final cancel = find.byKey(const ValueKey('cancel-sos'));
        expect(cancel.hitTestable(), findsOneWidget);
        // Countdown actions cannot open a sheet over its cancel button.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('pair-watch')),
          150,
        );
        final pair = tester.widget<IconButton>(
          find.byKey(const ValueKey('pair-watch')),
        );
        expect(pair.onPressed, isNull);
        await tester.tap(cancel);
        await tester.pump();
        expect(cancel, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'watch pairing keyboard advances and dismisses without submitting',
    (tester) async {
      await showWatch(tester, uzbek: false, textScale: 1.3);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('pair-watch')),
        100,
      );
      await tester.tap(find.byKey(const ValueKey('pair-watch')));
      await tester.pumpAndSettle();
      final id = find.byKey(const ValueKey('watch-pair-device-id'));
      final code = find.byKey(const ValueKey('watch-pair-code'));
      await tester.showKeyboard(id);
      await tester.enterText(id, 'synthetic-watch');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      final codeEditable = find.descendant(
        of: code,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(codeEditable).focusNode.hasFocus,
        isTrue,
      );
      await tester.enterText(code, '123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(codeEditable).focusNode.hasFocus,
        isFalse,
      );
      expect(find.byKey(const ValueKey('watch-pair-code')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'metric details close on a small screen and one tap returns to pulse',
    (tester) async {
      await showWatch(tester, textScale: 1.5);
      await tester.scrollUntilVisible(find.byTooltip('Qadam'), 100);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Qadam'));
      await tester.pumpAndSettle();
      final close = find.byKey(const ValueKey('close-metric'));
      expect(close.hitTestable(), findsOneWidget);
      // Read the rendered color: a dark Theme alone does not replace the
      // modal route's inherited DefaultTextStyle from the light phone theme.
      final title = tester.renderObject<RenderParagraph>(find.text('Qadam'));
      expect(title.text.style!.color!.computeLuminance(), greaterThan(.5));
      await tester.tap(close);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('back-to-pulse')),
        150,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('back-to-pulse')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('measure-pulse')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final uzbek in [true, false]) {
    testWidgets(
      'watch info uses readable labels instead of native codes ($uzbek)',
      (tester) async {
        capabilities = {
          'passive_data_types': [
            'HEART_RATE_BPM',
            'STEPS_DAILY',
            'DISTANCE_DAILY',
          ],
          'exercise_types': [
            {
              'type': 'WALKING',
              'data_types': ['HEART_RATE_BPM'],
            },
          ],
        };
        await showWatch(tester, uzbek: uzbek, textScale: 1.5);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('watch-info')),
          150,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('watch-info')));
        await tester.pumpAndSettle();
        expect(find.textContaining('HEART_RATE_BPM'), findsNothing);
        expect(find.textContaining('STEPS_DAILY'), findsNothing);
        expect(find.text('WALKING'), findsNothing);
        expect(find.text(uzbek ? 'Puls' : 'Пульс'), findsOneWidget);
        expect(find.text(uzbek ? 'Yurish' : 'Ходьба'), findsOneWidget);
        final title = tester.renderObject<RenderParagraph>(
          find.text(uzbek ? 'Soat holati' : 'Состояние часов'),
        );
        expect(title.text.style!.color!.computeLuminance(), greaterThan(.5));
        final close = find.byKey(const ValueKey('close-watch-info'));
        expect(close.hitTestable(), findsOneWidget);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(close, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
