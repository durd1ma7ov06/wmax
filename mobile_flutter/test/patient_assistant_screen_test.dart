import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/api/patient_record_api.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/patient_assistant_screen.dart';

final _previewKey = GlobalKey();

PatientSummary _patient(String id) => PatientSummary(
  id: id,
  fullName: 'Synthetic $id',
  relationship: 'Oila',
  accessToken: '',
  level: AlertLevel.noData,
  diagnosis: '',
  age: 60,
);

class _FakeApi extends PatientRecordApi {
  int analyses = 0;
  int chats = 0;
  int explanations = 0;
  bool? consent;
  String? sentPatient;
  List<Map<String, String>>? history;
  Future<Map<String, dynamic>> Function()? analysisResult;
  Future<Map<String, dynamic>> Function()? chatResult;

  @override
  Future<Map<String, dynamic>> fetchAnalysis(
    String patientId, {
    required String language,
  }) async {
    analyses++;
    return analysisResult == null
        ? {
            'summary': 'Synthetic recorded summary',
            'evidence': ['Recorded evidence'],
            'missing_data': ['Missing readings'],
            'limitations': 'Observation only',
            'source': 'observed_data',
          }
        : await analysisResult!();
  }

  @override
  Future<Map<String, dynamic>> explainAnalysis(
    String patientId, {
    required String language,
    required bool contextConsent,
  }) async {
    explanations++;
    consent = contextConsent;
    return {'answer': 'Synthetic AI explanation', 'source': 'ai'};
  }

  @override
  Future<Map<String, dynamic>> sendChat(
    String patientId, {
    required String message,
    required String language,
    required List<Map<String, String>> history,
    required bool contextConsent,
  }) async {
    chats++;
    consent = contextConsent;
    sentPatient = patientId;
    this.history = history;
    return chatResult == null
        ? {'answer': 'Synthetic AI response', 'source': 'ai'}
        : await chatResult!();
  }
}

Future<void> _pump(
  WidgetTester tester,
  _FakeApi api, {
  String id = 'a',
  bool uzbek = true,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: RepaintBoundary(
        key: _previewKey,
        child: PatientAssistantScreen(
          patient: _patient(id),
          isUzbek: uzbek,
          api: api,
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _chat(WidgetTester tester, {bool uzbek = true}) async {
  await tester.tap(find.text(uzbek ? 'AI chat' : 'AI-чат'));
  await tester.pumpAndSettle();
}

Future<void> _consent(WidgetTester tester) async {
  final checkbox = find.descendant(
    of: find.byKey(const ValueKey('assistant-context-consent')),
    matching: find.byType(Checkbox),
  );
  await tester.scrollUntilVisible(
    checkbox,
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(checkbox);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String name) async {
  final directory = Platform.environment['WMAX_UI_PREVIEW_DIR'];
  if (directory == null) return;
  await tester.runAsync(() async {
    final boundary =
        _previewKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final picture = await boundary.toImage(pixelRatio: 2);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File(
      '$directory/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    picture.dispose();
  });
}

void main() {
  setUpAll(() async {
    final font = Platform.environment['WMAX_UI_PREVIEW_FONT'];
    if (font == null) return;
    final loader = FontLoader('Roboto');
    loader.addFont(
      Future.value(ByteData.sublistView(File(font).readAsBytesSync())),
    );
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  testWidgets(
    'analysis is requested explicitly and distinguishes recorded evidence',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeApi();
      await _pump(tester, api);
      expect(api.analyses, 0);
      final analyze = find.byKey(const ValueKey('assistant-analyze'));
      await tester.ensureVisible(analyze);
      await tester.tap(analyze);
      await tester.pumpAndSettle();
      expect(api.analyses, 1);
      expect(find.text('Synthetic recorded summary'), findsOneWidget);
      expect(find.text('Recorded evidence'), findsOneWidget);
      expect(find.text('Missing readings'), findsOneWidget);
      expect(find.text('AI javobi'), findsNothing);
      await _save(tester, 'assistant-recorded-summary');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AI explanation is a separate consented request after recorded summary',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeApi();
      await _pump(tester, api);
      await tester.ensureVisible(
        find.byKey(const ValueKey('assistant-analyze')),
      );
      await tester.tap(find.byKey(const ValueKey('assistant-analyze')));
      await tester.pumpAndSettle();
      expect(api.explanations, 0);
      final explain = find.byKey(const ValueKey('assistant-explain'));
      await tester.scrollUntilVisible(
        explain,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(explain).onPressed, isNull);
      await _consent(tester);
      await tester.ensureVisible(explain);
      await tester.tap(explain);
      await tester.pumpAndSettle();
      expect(api.explanations, 1);
      expect(api.consent, isTrue);
      expect(find.text('Synthetic AI explanation'), findsOneWidget);
      await _save(tester, 'assistant-ai-explanation');
    },
  );

  testWidgets(
    'chat requires selected-patient consent and sends bounded history',
    (tester) async {
      final api = _FakeApi();
      await _pump(tester, api);
      await _chat(tester);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'Explain my record',
      );
      await tester.pump();
      final send = find.byKey(const ValueKey('assistant-send'));
      expect(tester.widget<IconButton>(send).onPressed, isNull);
      await _consent(tester);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(api.chats, 1);
      expect(api.consent, isTrue);
      expect(api.sentPatient, 'a');
      expect(api.history, isEmpty);
      expect(find.text('Synthetic AI response'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'One more question',
      );
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(api.history, hasLength(2));
      expect(api.history!.first['role'], 'user');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('assistant-clear')),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('assistant-clear')));
      await tester.pumpAndSettle();
      expect(find.text('Synthetic AI response'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unavailable AI keeps draft and never fabricates an answer', (
    tester,
  ) async {
    final api = _FakeApi()
      ..chatResult = () async => throw const PatientRecordApiException(
        statusCode: 503,
        message: 'unavailable',
      );
    await _pump(tester, api);
    await _chat(tester);
    await _consent(tester);
    await tester.enterText(
      find.byKey(const ValueKey('assistant-message')),
      'Keep my question',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('assistant-send')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('assistant-message')),
    );
    expect(field.controller!.text, 'Keep my question');
    expect(
      find.textContaining('AI hozir javob bera olmayapti'),
      findsOneWidget,
    );
    expect(find.text('AI javobi'), findsNothing);
    expect(api.chats, 1);
    api.chatResult = null;
    await tester.tap(find.byKey(const ValueKey('assistant-send')));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic AI response'), findsOneWidget);
    expect(api.history, isEmpty);
  });

  testWidgets(
    'pending old patient responses and consent never cross to new patient',
    (tester) async {
      final analysis = Completer<Map<String, dynamic>>();
      final reply = Completer<Map<String, dynamic>>();
      final api = _FakeApi();
      api.analysisResult = () => analysis.future;
      api.chatResult = () => reply.future;
      await _pump(tester, api);
      await tester.ensureVisible(
        find.byKey(const ValueKey('assistant-analyze')),
      );
      await tester.tap(find.byKey(const ValueKey('assistant-analyze')));
      await tester.pump();
      await _chat(tester);
      await _consent(tester);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'Old patient question',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await tester.pump();
      await _pump(tester, api, id: 'b');
      analysis.complete({'summary': 'Old patient summary'});
      reply.complete({'answer': 'Old patient answer', 'source': 'ai'});
      await tester.pumpAndSettle();
      expect(find.text('Old patient summary'), findsNothing);
      await _chat(tester);
      expect(find.text('Old patient answer'), findsNothing);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('assistant-context-consent')),
            )
            .value,
        isFalse,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('assistant-message')))
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Russian large-text chat remains usable with a small keyboard viewport',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, _FakeApi(), uzbek: false, scale: 1.3);
      await _chat(tester, uzbek: false);
      await _consent(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      final field = find.byKey(const ValueKey('assistant-message'));
      await tester.showKeyboard(field);
      await tester.enterText(field, 'Вопрос о карте\nВторая строка');
      await tester.pump();
      await tester.pumpAndSettle();
      final send = find.byKey(const ValueKey('assistant-send'));
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.getRect(send).bottom, lessThanOrEqualTo(240));
      expect(tester.takeException(), isNull);
      await _save(tester, 'assistant-russian-keyboard');
    },
  );

  testWidgets(
    'embedded AI has one patient header and keeps composer above keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _FakeApi();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) {
              final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
              return Scaffold(
                appBar: AppBar(title: const Text('Parent dashboard')),
                body: Column(
                  children: [
                    const SizedBox(
                      height: 60,
                      child: Center(child: Text('Synthetic a')),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: keyboard ? 0 : 100),
                        child: PatientAssistantScreen(
                          patient: _patient('a'),
                          isUzbek: false,
                          embedded: true,
                          api: api,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Synthetic a'), findsOneWidget);
      await _chat(tester, uzbek: false);
      await _consent(tester);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-message')),
        'Объясните записи',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assistant-send')));
      await tester.pumpAndSettle();
      final clear = find.byKey(const ValueKey('assistant-clear'));
      await tester.scrollUntilVisible(
        clear,
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(clear, findsOneWidget);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('Synthetic AI response'), findsNothing);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      final field = find.byKey(const ValueKey('assistant-message'));
      await tester.showKeyboard(field);
      await tester.enterText(field, 'Вопрос\nВторая строка');
      await tester.pumpAndSettle();
      final send = find.byKey(const ValueKey('assistant-send'));
      expect(send.hitTestable(), findsOneWidget);
      expect(tester.getRect(send).bottom, lessThanOrEqualTo(240));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'forbidden analysis shows access error rather than clinical content',
    (tester) async {
      final api = _FakeApi()
        ..analysisResult = () async => throw const PatientRecordApiException(
          statusCode: 403,
          message: 'denied',
        );
      await _pump(tester, api);
      await tester.ensureVisible(
        find.byKey(const ValueKey('assistant-analyze')),
      );
      await tester.tap(find.byKey(const ValueKey('assistant-analyze')));
      await tester.pumpAndSettle();
      expect(find.textContaining('kirish ruxsati yo‘q'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('assistant-analysis-summary')),
        findsNothing,
      );
    },
  );
}
