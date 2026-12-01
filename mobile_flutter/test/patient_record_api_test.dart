import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_flutter/api/patient_record_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'wmax_base_url': 'https://synthetic.invalid',
      'wmax_access_token': 'synthetic-session',
    }),
  );

  test('medical writes use patient scope and session authentication', () async {
    final sent = <http.Request>[];
    final api = PatientRecordApi(
      client: MockClient((request) async {
        sent.add(request);
        return http.Response('{}', 201);
      }),
    );
    await api.addMeasurement('patient-a', {'weight_kg': 72.5});
    expect(sent.single.url.path, '/api/v1/patients/patient-a/measurements');
    expect(sent.single.headers['Authorization'], 'Bearer synthetic-session');
    expect(jsonDecode(sent.single.body), {'weight_kg': 72.5});
  });

  test(
    'denied medical save never reports success or exposes response data',
    () async {
      final api = PatientRecordApi(
        client: MockClient(
          (_) async =>
              http.Response('{"detail":"sensitive synthetic record"}', 403),
        ),
      );
      await expectLater(
        api.addAllergy('patient-a', {'substance': 'synthetic'}),
        throwsA(
          isA<PatientRecordApiException>()
              .having((e) => e.statusCode, 'status', 403)
              .having((e) => e.message, 'message', 'Access denied'),
        ),
      );
    },
  );

  test(
    'chat sends bounded history and explicit medical-context consent',
    () async {
      late http.Request sent;
      final api = PatientRecordApi(
        client: MockClient((request) async {
          sent = request;
          return http.Response(
            '{"answer":"synthetic reply","source":"ai"}',
            200,
          );
        }),
      );
      await api.sendChat(
        'patient-b',
        message: 'Savol',
        language: 'uz',
        history: [],
        contextConsent: true,
      );
      expect(sent.url.path, '/api/v1/patients/patient-b/assistant/chat');
      expect(jsonDecode(sent.body)['context_consent'], isTrue);
      expect(jsonDecode(sent.body)['history'], isEmpty);
    },
  );

  test('assistant outage is surfaced rather than a fabricated reply', () async {
    final api = PatientRecordApi(
      client: MockClient((_) async => http.Response('{}', 503)),
    );
    await expectLater(
      api.sendChat(
        'patient-a',
        message: 'Savol',
        language: 'uz',
        history: [],
        contextConsent: true,
      ),
      throwsA(
        isA<PatientRecordApiException>().having(
          (e) => e.statusCode,
          'status',
          503,
        ),
      ),
    );
  });
}
