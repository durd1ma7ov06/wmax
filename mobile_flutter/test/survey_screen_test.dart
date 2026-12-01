import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/survey_screen.dart';

void main() {
  final samplePatient = PatientSummary(
    id: 'test-patient-uuid',
    fullName: 'Otabek Ro‘zmetov',
    relationship: 'Ota',
    accessToken: 'test-token',
    level: AlertLevel.green,
    diagnosis: 'IBS',
    age: 65,
  );

  final sampleSurvey = {
    'id': 'daily_wellness',
    'title_uz': 'Bugungi salomatlik tekshiruvi (Check-in)',
    'title_ru': 'Ежедневный опрос о самочувствии',
    'questions': {
      'title_uz': 'Bugungi salomatlik tekshiruvi (Check-in)',
      'title_ru': 'Ежедневный опрос о самочувствии',
      'description_uz': 'Klinik monitoring uchun qisqa savollarga javob bering',
      'description_ru': 'Короткий опрос о самочувствии',
      'items': [
        {
          'id': 'q1',
          'text_uz': 'Bugun umumiy ahvolingiz qanday?',
          'text_ru': 'Как вы себя чувствуете сегодня?',
          'options': [
            {'id': 'good', 'score': 0, 'text_uz': 'Yaxshi, bezovtalik yo‘q'},
            {'id': 'poor', 'score': 2, 'text_uz': 'Yomon, noqulaylik sezilmoqda'},
          ],
        },
        {
          'id': 'q2',
          'text_uz': 'Ko‘krak sohasida og‘riq bormi?',
          'text_ru': 'Есть ли боль в груди?',
          'options': [
            {'id': 'no', 'score': 0, 'text_uz': 'Yo‘q, hammasi joyida'},
            {'id': 'yes', 'score': 3, 'text_uz': 'Ha, og‘riq bor'},
          ],
        },
      ],
    },
  };

  testWidgets('SurveyScreen steps through questions and submits answers', (
    WidgetTester tester,
  ) async {
    Map<String, dynamic>? submittedAnswers;
    double? submittedScore;

    await tester.pumpWidget(
      MaterialApp(
        home: SurveyScreen(
          surveyId: 'daily_wellness',
          patient: samplePatient,
          isUzbek: true,
          surveyLoader: (id) async => sampleSurvey,
          submitHandler: ({
            required surveyId,
            required patientId,
            required answers,
            perQuestionMs,
            score,
          }) async {
            submittedAnswers = answers;
            submittedScore = score;
            return {'id': 'resp-1', 'submitted_at': '2026-11-09T22:00:00Z'};
          },
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify first question
    expect(find.text('Bugungi salomatlik tekshiruvi (Check-in)'), findsOneWidget);
    expect(find.text('Bugun umumiy ahvolingiz qanday?'), findsOneWidget);
    expect(find.text('Yaxshi, bezovtalik yo‘q'), findsOneWidget);

    // Select option for Q1
    await tester.tap(find.text('Yaxshi, bezovtalik yo‘q'));
    await tester.pumpAndSettle();

    // Tap next
    await tester.tap(find.text('Keyingisi'));
    await tester.pumpAndSettle();

    // Verify second question
    expect(find.text('Ko‘krak sohasida og‘riq bormi?'), findsOneWidget);

    // Select option for Q2 (e.g. Yes with score 3)
    await tester.tap(find.text('Ha, og‘riq bor'));
    await tester.pumpAndSettle();

    // Tap submit
    await tester.tap(find.text('Yakunlash va yuborish'));
    await tester.pumpAndSettle();

    // Verify submission data
    expect(submittedAnswers?['q1'], 'good');
    expect(submittedAnswers?['q2'], 'yes');
    expect(submittedScore, 3.0);

    // Verify success confirmation view
    expect(find.text('Rahmat! Javoblar qabul qilindi'), findsOneWidget);
    expect(find.text('Bosh sahifaga qaytish'), findsOneWidget);
  });
}
