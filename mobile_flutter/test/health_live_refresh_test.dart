import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/models/health_summary.dart';
import 'package:mobile_flutter/models/models.dart';
import 'package:mobile_flutter/screens/health_screen.dart';
import 'package:mobile_flutter/services/realtime_service.dart';

const patientId = 'synthetic-patient';

PatientSummary patient(String id) => PatientSummary(
  id: id,
  fullName: 'Synthetic',
  relationship: 'Ota',
  accessToken: '',
  level: AlertLevel.noData,
  diagnosis: '',
  age: 70,
);

HealthSummaryData summary(int pulse) => HealthSummaryData(
  windowDays: 7,
  freshness: 'fresh',
  lastSampleAt: DateTime.now(),
  metrics: {
    'heart_rate_bpm': VitalSummary(
      latest: MetricPoint(
        value: pulse.toDouble(),
        at: DateTime.now(),
        source: 'wear_health_services',
      ),
      samplesN: 1,
    ),
  },
);

Future<void> show(
  WidgetTester tester,
  HealthSummaryLoader loader,
  Stream<RealtimeEvent> updates, {
  bool active = true,
  String id = patientId,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HealthScreen(
          isUzbek: true,
          patient: patient(id),
          loader: loader,
          updates: updates,
          active: active,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  late StreamController<RealtimeEvent> updates;
  setUp(() => updates = StreamController<RealtimeEvent>.broadcast(sync: true));
  tearDown(() => updates.close());

  void cleanup(WidgetTester tester) => addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('visible health readings refresh without a manual pull', (
    tester,
  ) async {
    cleanup(tester);
    var pulse = 72;
    var calls = 0;
    await show(tester, (_, _) async {
      calls++;
      return summary(pulse);
    }, updates.stream);
    await tester.pump();
    expect(find.text('72'), findsOneWidget);
    pulse = 88;
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(calls, 2);
    expect(find.text('88'), findsOneWidget);
    expect(find.text('72'), findsNothing);
  });

  testWidgets(
    'paused and inactive tabs stop polling, returning refreshes immediately',
    (tester) async {
      cleanup(tester);
      var calls = 0;
      Future<HealthSummaryData> load(PatientSummary p, int days) async {
        calls++;
        return summary(72);
      }

      await show(tester, load, updates.stream);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 45));
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(calls, 2);
      await show(tester, load, updates.stream, active: false);
      await tester.pump(const Duration(seconds: 45));
      expect(calls, 2);
      await show(tester, load, updates.stream);
      await tester.pump();
      expect(calls, 3);
    },
  );

  testWidgets(
    'only this patient events refresh, bursts coalesce during a request',
    (tester) async {
      cleanup(tester);
      var calls = 0;
      var pulse = 72;
      Completer<HealthSummaryData>? pending;
      await show(tester, (_, _) {
        calls++;
        return pending?.future ?? Future.value(summary(pulse));
      }, updates.stream);
      await tester.pump();
      updates.add(
        const RealtimeEvent(
          topic: 'reading.accepted',
          payload: {'patient_id': 'someone-else'},
        ),
      );
      await tester.pump();
      expect(calls, 1);
      pending = Completer<HealthSummaryData>();
      const event = RealtimeEvent(
        topic: 'reading.accepted',
        payload: {'patient_id': patientId},
      );
      updates.add(event);
      updates.add(event);
      updates.add(event);
      await tester.pump();
      expect(calls, 2);
      final request = pending;
      pending = null;
      pulse = 88;
      request.complete(summary(80));
      await tester.pump();
      await tester.pump();
      expect(calls, 3);
      expect(find.text('88'), findsOneWidget);
    },
  );

  testWidgets(
    'a late response cannot paint the previous patient after switching',
    (tester) async {
      cleanup(tester);
      final oldRequest = Completer<HealthSummaryData>();
      Future<HealthSummaryData> load(PatientSummary p, int days) =>
          p.id == patientId ? oldRequest.future : Future.value(summary(88));
      await show(tester, load, updates.stream);
      await show(tester, load, updates.stream, id: 'new-patient');
      await tester.pump();
      oldRequest.complete(summary(72));
      await tester.pump();
      expect(find.text('88'), findsOneWidget);
      expect(find.text('72'), findsNothing);
    },
  );
}
