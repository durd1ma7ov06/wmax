import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/widgets/language_selector.dart';

void main() {
  testWidgets('language choices select the requested language explicitly', (
    tester,
  ) async {
    final selections = <bool>[];
    var isUzbek = false;
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => LanguageSelectorBadge(
              isUzbek: isUzbek,
              onSelectLang: (selected) {
                selections.add(selected);
                setState(() => isUzbek = selected);
              },
            ),
          ),
        ),
      ),
    );
    final uz = find.byKey(const ValueKey('language-uz'));
    final ru = find.byKey(const ValueKey('language-ru'));
    expect(find.text('UZ'), findsOneWidget);
    expect(find.text('RU'), findsOneWidget);
    expect(tester.getSemantics(ru).flagsCollection.isSelected.value == 1, isTrue);
    expect(tester.getSemantics(uz).flagsCollection.isSelected.value == 1, isFalse);
    await tester.tap(uz);
    await tester.pumpAndSettle();
    expect(selections, [true]);
    expect(tester.getSemantics(uz).flagsCollection.isSelected.value == 1, isTrue);
    await tester.tap(uz);
    await tester.pumpAndSettle();
    expect(selections, [true]);
    await tester.tap(ru);
    await tester.pumpAndSettle();
    expect(selections, [true, false]);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('account language choices fit a small phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: ListTile(
              leading: const Icon(Icons.language_rounded, size: 36),
              title: const Text('Язык'),
              trailing: LanguageSelectorBadge(
                isUzbek: false,
                onSelectLang: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final language in ['language-uz', 'language-ru']) {
      final size = tester.getSize(find.byKey(ValueKey(language)));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });
}
