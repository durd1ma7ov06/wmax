import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/services/realtime_service.dart';

class MockWebSocketStream extends Stream<dynamic> {
  final StreamController<dynamic> _controller = StreamController<dynamic>();

  void emit(dynamic data) => _controller.add(data);
  void emitError(Object error) => _controller.addError(error);
  void close() => _controller.close();

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return _controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RealtimeService Tests', () {
    test('RealtimeEvent parses reading.accepted payload', () {
      final json = {
        'id': 101,
        'topic': 'reading.accepted',
        'payload': {
          'patient_id': '44444444-4444-4444-4444-444444444444',
          'windows': ['w1'],
        },
        'created_at': '2026-11-09T05:30:00Z',
      };

      final event = RealtimeEvent.fromJson(json);
      expect(event.topic, 'reading.accepted');
      expect(event.id, 101);
      expect(event.patientId, '44444444-4444-4444-4444-444444444444');
      expect(
        event.isForPatient('44444444-4444-4444-4444-444444444444'),
        isTrue,
      );
      expect(
        event.isForPatient('55555555-5555-5555-5555-555555555555'),
        isFalse,
      );
    });

    test('RealtimeService connects and forwards events from mock socket',
        () async {
      final mockSocket = MockWebSocketStream();
      String? connectedUrl;
      List<String>? connectedProtocols;

      final service = RealtimeService.testable(
        connector: (url, {protocols, headers}) async {
          connectedUrl = url;
          connectedProtocols = protocols?.toList();
          return mockSocket;
        },
      );

      expect(service.status.value, RealtimeStatus.disconnected);

      final eventsReceived = <RealtimeEvent>[];
      final sub = service.events.listen(eventsReceived.add);

      await service.connect(
        baseUrl: 'https://wmax.boos.uz',
        token: 'test_token_123',
      );

      expect(service.status.value, RealtimeStatus.connected);
      expect(connectedUrl, 'wss://wmax.boos.uz/api/v1/realtime/ws');
      expect(connectedProtocols, contains('wmax'));
      expect(connectedProtocols, contains('bearer.test_token_123'));

      // Emit reading event
      mockSocket.emit(jsonEncode({
        'topic': 'reading.accepted',
        'payload': {'patient_id': '44444444-4444-4444-4444-444444444444'},
      }));

      await Future.delayed(const Duration(milliseconds: 50));

      expect(eventsReceived.length, 1);
      expect(eventsReceived.first.topic, 'reading.accepted');
      expect(
        eventsReceived.first.patientId,
        '44444444-4444-4444-4444-444444444444',
      );

      service.disconnect();
      expect(service.status.value, RealtimeStatus.disconnected);
      await sub.cancel();
      service.dispose();
    });
  });
}
