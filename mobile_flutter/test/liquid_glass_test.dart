import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/widgets/liquid_glass.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LiquidGlassCard', () {
    testWidgets('renders child content with frosted glass and border', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiquidGlassCard(
              padding: EdgeInsets.all(20),
              child: Text('Card Content'),
            ),
          ),
        ),
      );

      expect(find.text('Card Content'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('supports alert and accent factory constructors with aura glow', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                LiquidGlassCard.alert(child: Text('Emergency Alert')),
                LiquidGlassCard.accent(child: Text('Active Patient')),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Emergency Alert'), findsOneWidget);
      expect(find.text('Active Patient'), findsOneWidget);
      expect(find.byType(LiquidGlassCard), findsNWidgets(2));
    });

    testWidgets('fires onTap callback and micro-bounce on press', (
      tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiquidGlassCard(
              onTap: () => tapped = true,
              child: const Text('Interactive Card'),
            ),
          ),
        ),
      );

      expect(find.text('Interactive Card'), findsOneWidget);

      await tester.tap(find.text('Interactive Card'));
      await tester.pumpAndSettle();

      expect(tapped, isTrue);
    });
  });

  group('LiquidGlassButton', () {
    testWidgets('renders variants and handles click events', (
      tester,
    ) async {
      var primaryClicked = false;
      var secondaryClicked = false;
      var dangerClicked = false;
      var ghostClicked = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  LiquidGlassButton(
                    label: 'Primary Button',
                    icon: const Icon(Icons.bolt),
                    onPressed: () => primaryClicked = true,
                  ),
                  LiquidGlassButton(
                    variant: LiquidGlassButtonVariant.secondary,
                    label: 'Secondary Button',
                    onPressed: () => secondaryClicked = true,
                  ),
                  LiquidGlassButton(
                    variant: LiquidGlassButtonVariant.danger,
                    label: 'Emergency SOS',
                    onPressed: () => dangerClicked = true,
                  ),
                  LiquidGlassButton(
                    variant: LiquidGlassButtonVariant.ghost,
                    label: 'Ghost Button',
                    onPressed: () => ghostClicked = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Primary Button'), findsOneWidget);
      expect(find.text('Secondary Button'), findsOneWidget);
      expect(find.text('Emergency SOS'), findsOneWidget);
      expect(find.text('Ghost Button'), findsOneWidget);

      await tester.tap(find.text('Primary Button'));
      await tester.pumpAndSettle();
      expect(primaryClicked, isTrue);

      await tester.tap(find.text('Secondary Button'));
      await tester.pumpAndSettle();
      expect(secondaryClicked, isTrue);

      await tester.tap(find.text('Emergency SOS'));
      await tester.pumpAndSettle();
      expect(dangerClicked, isTrue);

      await tester.tap(find.text('Ghost Button'));
      await tester.pumpAndSettle();
      expect(ghostClicked, isTrue);
    });

    testWidgets('shows CircularProgressIndicator when isLoading is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiquidGlassButton(
              label: 'Loading Button',
              isLoading: true,
              onPressed: null,
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading Button'), findsNothing);
    });
  });

  group('LiquidGlassPill', () {
    testWidgets('renders selected and unselected persona states', (
      tester,
    ) async {
      var selectedTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                LiquidGlassPill(
                  label: 'Ota (Active)',
                  icon: Icons.person_rounded,
                  selected: true,
                  color: const Color(0xFF0284C7),
                  badge: 'Online',
                  onTap: () => selectedTapped = true,
                ),
                const LiquidGlassPill(
                  label: 'Ona',
                  icon: Icons.person_outline_rounded,
                  selected: false,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Ota (Active)'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Ona'), findsOneWidget);

      await tester.tap(find.text('Ota (Active)'));
      await tester.pump();
      expect(selectedTapped, isTrue);
    });
  });

  group('LiquidGlassNavBar', () {
    testWidgets('renders floating navbar items and handles tab switching', (
      tester,
    ) async {
      int activeIndex = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: const Center(child: Text('Main Page')),
                bottomNavigationBar: LiquidGlassNavBar(
                  currentIndex: activeIndex,
                  onTap: (index) {
                    setState(() => activeIndex = index);
                  },
                  items: const [
                    LiquidGlassNavItem(
                      icon: Icons.monitor_heart_outlined,
                      activeIcon: Icons.monitor_heart_rounded,
                      label: 'Monitoring',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.favorite_outline,
                      activeIcon: Icons.favorite,
                      label: 'Health',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.watch_outlined,
                      activeIcon: Icons.watch_rounded,
                      label: 'Devices',
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.notifications_none,
                      activeIcon: Icons.notifications,
                      label: 'Alerts',
                      hasAlert: true,
                    ),
                    LiquidGlassNavItem(
                      icon: Icons.person_outline,
                      activeIcon: Icons.person,
                      label: 'Profile',
                      badge: '1',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Monitoring'), findsOneWidget);
      expect(find.text('Health'), findsOneWidget);
      expect(find.text('Devices'), findsOneWidget);
      expect(find.text('Alerts'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // badge count

      // Tap on Devices (index 2)
      await tester.tap(find.byKey(const ValueKey('nav-2')));
      await tester.pumpAndSettle();

      expect(activeIndex, 2);
    });
  });

  group('LiquidAmbientBackground', () {
    testWidgets('renders background and isolates repaint boundary', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiquidAmbientBackground(
              animated: false,
              child: Center(child: Text('Under Liquid Glass')),
            ),
          ),
        ),
      );

      expect(find.text('Under Liquid Glass'), findsOneWidget);
      expect(find.byType(RepaintBoundary), findsWidgets);
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });

  group('LiquidGlassDecoration', () {
    test('creates card and pill decorations with proper gradients and shadows', () {
      final cardDeco = LiquidGlassDecoration.card(
        glowColor: const Color(0xFFEF4444),
        isDark: false,
      );
      expect(cardDeco.borderRadius, BorderRadius.circular(24.0));
      expect(cardDeco.boxShadow, isNotEmpty);

      final pillDeco = LiquidGlassDecoration.pill(
        selected: true,
        color: const Color(0xFF0284C7),
      );
      expect(pillDeco.gradient, isNotNull);
      expect(pillDeco.borderRadius, BorderRadius.circular(100));
    });
  });
}
