import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/subscription_screen.dart';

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

  testWidgets('SubscriptionScreen renders plans and handles plan switching', (
    WidgetTester tester,
  ) async {
    String? subscribedPlan;
    String? subscribedProvider;

    await tester.pumpWidget(
      MaterialApp(
        home: SubscriptionScreen(
          isUzbek: true,
          patient: samplePatient,
          subscriptionLoader: ({patientId}) async => {
            'plan': 'free',
            'plan_name': 'Free (Baza)',
            'is_trial': true,
            'trial_days_left': 7,
          },
          plansLoader: () async => {
            'free': {'price_uzs': 0},
            'premium': {'price_uzs': 59000},
            'premium_doc': {'price_uzs': 249000},
          },
          subscribeHandler: ({
            required plan,
            provider = 'payme',
            patientId,
            cardToken,
          }) async {
            subscribedPlan = plan;
            subscribedProvider = provider;
            return {'success': true};
          },
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify current subscription card
    expect(find.text('Tariflar va Obuna'), findsOneWidget);
    expect(find.text('Free (Baza)'), findsNWidgets(2));
    expect(find.text('Sinov davri: 7 kun qoldi'), findsOneWidget);

    // Verify available plan options
    expect(find.text('Premium (Tahliliy)'), findsOneWidget);
    expect(find.text('Premium + Shifokor'), findsOneWidget);

    // Verify payment providers
    expect(find.text('Payme'), findsOneWidget);
    expect(find.text('Click'), findsOneWidget);
    expect(find.text('Uzum Bank'), findsOneWidget);

    // Select Premium + Shifokor plan
    final planDoc = find.text('Premium + Shifokor');
    await tester.scrollUntilVisible(planDoc, 150);
    await tester.tap(planDoc);
    await tester.pumpAndSettle();

    // Select Click provider
    final clickBtn = find.text('Click');
    await tester.scrollUntilVisible(clickBtn, 150);
    await tester.tap(clickBtn);
    await tester.pumpAndSettle();

    // Tap confirm button
    final confirmBtn = find.text('Tarifni tasdiqlash');
    await tester.scrollUntilVisible(confirmBtn, 150);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    expect(subscribedPlan, 'premium_doc');
    expect(subscribedProvider, 'click');
  });
}
