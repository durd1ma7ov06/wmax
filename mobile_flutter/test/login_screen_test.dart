import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/screens/login_screen.dart';

final _previewKey = GlobalKey();

Future<void> _pumpLogin(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool uz = true,
  double textScale = 1,
  bool reduceMotion = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: RepaintBoundary(
        key: _previewKey,
        child: CaregiverLoginScreen(
          isUzbek: uz,
          onToggleLang: () {},
          onLoginSuccess: (_) =>
              fail('Layout and validation tests must never log in.'),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/images/login-heart-3d.png'),
      tester.element(find.byType(CaregiverLoginScreen)),
    );
  });
  if (reduceMotion) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _savePreview(WidgetTester tester, String name) async {
  final directory = Platform.environment['LOGIN_PREVIEW_DIR'];
  if (directory == null) return;
  final boundary =
      _previewKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File(
      '$directory/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    // Optional local font for exported previews; CI does not need this file.
    final font = Platform.environment['LOGIN_PREVIEW_FONT'];
    if (font != null) {
      final loader = FontLoader('Roboto');
      loader.addFont(
        Future.value(ByteData.sublistView(File(font).readAsBytesSync())),
      );
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });

  if (Platform.environment['LOGIN_MOTION_PREVIEW'] == 'true') {
    testWidgets('export login motion preview offline', (tester) async {
      await _pumpLogin(tester, reduceMotion: false);
      for (var frame = 0; frame < 64; frame++) {
        if (frame == 24) {
          await tester.tap(find.byKey(const ValueKey('login-role-relative')));
        }
        if (frame == 40) {
          await tester.tap(find.byKey(const ValueKey('login-role-doctor')));
        }
        if (frame == 52) {
          await tester.ensureVisible(
            find.byKey(const ValueKey('login-submit')),
          );
          await tester.tap(find.byKey(const ValueKey('login-submit')));
        }
        await tester.pump(const Duration(milliseconds: 100));
        await _savePreview(tester, 'frame-${frame.toString().padLeft(3, '0')}');
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('entrance and floating heart animate, then dispose cleanly', (
    tester,
  ) async {
    await _pumpLogin(tester, reduceMotion: false);
    final reveal = find.byKey(const ValueKey('login-reveal-0'));
    final initialOpacity = tester.widget<FadeTransition>(reveal).opacity.value;
    final heart = find.byKey(const ValueKey('login-floating-heart'));
    final initialY = tester.widget<Transform>(heart).transform.storage[13];
    await tester.pump(const Duration(milliseconds: 1200));
    expect(
      tester.widget<FadeTransition>(reveal).opacity.value,
      greaterThan(initialOpacity),
    );
    expect(
      tester.widget<Transform>(heart).transform.storage[13],
      isNot(initialY),
    );
    await tester.tap(find.byKey(const ValueKey('login-role-doctor')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('login-secret-doctor')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('login-role-relative')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('login-secret-relative')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion keeps the heart still and schedules no ambient frames',
    (tester) async {
      await _pumpLogin(tester);
      final heart = find.byKey(const ValueKey('login-floating-heart'));
      final initial = tester.widget<Transform>(heart).transform;
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<Transform>(heart).transform, initial);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion applies role background position immediately', (
    tester,
  ) async {
    await _pumpLogin(tester);
    // Activate the action without a pointer ripple from Material.
    tester
        .widget<InkWell>(find.byKey(const ValueKey('login-role-doctor')))
        .onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('login-top-orb'))),
      const Offset(-40, -20),
    );
    expect(find.byKey(const ValueKey('login-secret-doctor')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone login layout and 3D artwork render without overflow', (
    tester,
  ) async {
    await _pumpLogin(tester);
    expect(find.text('WMAX'), findsNothing);
    expect(find.text('Xush kelibsiz'), findsNothing);
    expect(find.byType(SingleChildScrollView), findsNothing);
    final button = tester.getRect(find.byKey(const ValueKey('login-submit')));
    expect(button.bottom, lessThanOrEqualTo(844));
    expect(find.byType(Image), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
    await _savePreview(tester, 'login-phone');
  });

  testWidgets('small Russian screen and keyboard fit without page scrolling', (
    tester,
  ) async {
    await _pumpLogin(
      tester,
      size: const Size(320, 640),
      uz: false,
      textScale: 1.5,
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Войти'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNothing);
    final button = tester.getRect(find.byKey(const ValueKey('login-submit')));
    expect(button.bottom, lessThanOrEqualTo(380));
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('role changes secret keyboard and visibility can be toggled', (
    tester,
  ) async {
    await _pumpLogin(tester);
    await tester.tap(find.byKey(const ValueKey('login-role-doctor')));
    await tester.pumpAndSettle();
    final secret = find.byKey(const ValueKey('login-secret-doctor'));
    expect(tester.widget<TextFormField>(secret).controller, isNotNull);
    var field = tester.widget<TextField>(
      find.descendant(of: secret, matching: find.byType(TextField)),
    );
    expect(field.keyboardType, TextInputType.visiblePassword);
    expect(field.obscureText, isTrue);
    await tester.ensureVisible(find.byTooltip('Ko‘rsatish'));
    await tester.tap(find.byTooltip('Ko‘rsatish'));
    await tester.pump();
    field = tester.widget<TextField>(
      find.descendant(of: secret, matching: find.byType(TextField)),
    );
    expect(field.obscureText, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'international phone paste normalizes and invalid login stays local',
    (tester) async {
      await _pumpLogin(tester);
      final phone = find.byKey(const ValueKey('login-phone'));
      await tester.enterText(phone, '+998 (90) 123-45-67');
      expect(
        tester.widget<TextFormField>(phone).controller!.text,
        '90 123 45 67',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('login-submit')));
      await tester.tap(find.byKey(const ValueKey('login-submit')));
      await tester.pumpAndSettle();
      expect(find.text('PIN kod 4–10 xonali bo‘lsin.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('tablet layout and real help sheet are usable', (tester) async {
    await _pumpLogin(tester, size: const Size(1024, 900));
    expect(tester.takeException(), isNull);
    await _savePreview(tester, 'login-tablet');
    await tester.tap(find.byTooltip('Yordam'));
    await tester.pumpAndSettle();
    expect(find.text('Hisobga kirish bo‘yicha yordam'), findsOneWidget);
    await tester.tap(find.text('Tushunarli'));
    await tester.pumpAndSettle();
    expect(find.text('Hisobga kirish bo‘yicha yordam'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
