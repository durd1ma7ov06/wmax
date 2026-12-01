import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'session_service.dart';

enum RealtimeStatus {
  disconnected,
  connecting,
  connected,
}

class RealtimeEvent {
  final String topic;
  final Map<String, dynamic> payload;
  final int? id;
  final String? createdAt;

  const RealtimeEvent({
    required this.topic,
    required this.payload,
    this.id,
    this.createdAt,
  });

  factory RealtimeEvent.fromJson(Map<String, dynamic> json) {
    return RealtimeEvent(
      topic: json['topic'] as String? ?? '',
      payload: (json['payload'] as Map<String, dynamic>?) ?? {},
      id: json['id'] as int?,
      createdAt: json['created_at'] as String?,
    );
  }

  String? get patientId => payload['patient_id']?.toString();

  bool isForPatient(String targetPatientId) {
    final pid = patientId;
    return pid != null && pid.toLowerCase() == targetPatientId.toLowerCase();
  }

  @override
  String toString() => 'RealtimeEvent(topic: $topic, patientId: $patientId)';
}

/// Type definition for websocket factory to enable robust unit testing
typedef WebSocketConnector = Future<dynamic> Function(
  String url, {
  Iterable<String>? protocols,
  Map<String, dynamic>? headers,
});

class RealtimeService {
  static final RealtimeService instance = RealtimeService._internal();

  final WebSocketConnector? _customConnector;
  dynamic _socket;
  StreamSubscription? _socketSub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;

  bool _isDisposed = false;
  bool _manualDisconnect = false;
  int _reconnectAttempts = 0;

  final ValueNotifier<RealtimeStatus> status =
      ValueNotifier<RealtimeStatus>(RealtimeStatus.disconnected);

  final StreamController<RealtimeEvent> _eventsController =
      StreamController<RealtimeEvent>.broadcast();

  Stream<RealtimeEvent> get events => _eventsController.stream;

  RealtimeService._internal([this._customConnector]);

  /// Factory constructor for testing with mock websocket connector
  factory RealtimeService.testable({WebSocketConnector? connector}) {
    return RealtimeService._internal(connector);
  }

  /// Connect to WMAX realtime websocket
  Future<void> connect({
    String? baseUrl,
    String? token,
    String topic = '*',
  }) async {
    if (_isDisposed) return;
    _manualDisconnect = false;

    // If already connected or connecting, do not open duplicate
    if (status.value == RealtimeStatus.connected ||
        status.value == RealtimeStatus.connecting) {
      return;
    }

    status.value = RealtimeStatus.connecting;

    try {
      final effectiveToken = token ?? await SessionService.getAccessToken();
      if (effectiveToken == null || effectiveToken.isEmpty) {
        status.value = RealtimeStatus.disconnected;
        return;
      }

      final rawBaseUrl = baseUrl ?? await SessionService.getBaseUrl();
      final uri = _resolveWebSocketUri(rawBaseUrl, topic);

      final protocols = <String>['wmax', 'bearer.$effectiveToken'];
      final headers = <String, dynamic>{
        'Authorization': 'Bearer $effectiveToken',
        'User-Agent': 'WmaxMobile/1.0',
      };

      final connector = _customConnector;
      if (connector != null) {
        _socket = await connector(
          uri.toString(),
          protocols: protocols,
          headers: headers,
        );
      } else {
        _socket = await WebSocket.connect(
          uri.toString(),
          protocols: protocols,
          headers: headers,
        ).timeout(const Duration(seconds: 10));
      }

      status.value = RealtimeStatus.connected;
      _reconnectAttempts = 0;
      _reconnectTimer?.cancel();

      // Listen for incoming realtime events
      _listenToSocket();

      // Setup periodic keepalive ping
      _startPingTimer();
    } catch (e) {
      status.value = RealtimeStatus.disconnected;
      _cleanupSocket();
      _scheduleReconnect(baseUrl: baseUrl, token: token, topic: topic);
    }
  }

  void _listenToSocket() {
    if (_socket == null) return;

    final stream = _socket is Stream ? _socket as Stream : null;
    if (stream == null) return;

    _socketSub = stream.listen(
      (data) {
        try {
          if (data is String) {
            final decoded = jsonDecode(data);
            if (decoded is Map<String, dynamic>) {
              final event = RealtimeEvent.fromJson(decoded);
              if (!_eventsController.isClosed) {
                _eventsController.add(event);
              }
            }
          }
        } catch (_) {
          // Ignore unparseable frames
        }
      },
      onError: (err) {
        status.value = RealtimeStatus.disconnected;
        _cleanupSocket();
        _scheduleReconnect();
      },
      onDone: () {
        status.value = RealtimeStatus.disconnected;
        _cleanupSocket();
        _scheduleReconnect();
      },
      cancelOnError: true,
    );
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (status.value != RealtimeStatus.connected || _socket == null) {
        timer.cancel();
        return;
      }
      try {
        if (_socket is WebSocket) {
          (_socket as WebSocket).pingInterval = const Duration(seconds: 15);
        } else {
          _socket.add(jsonEncode({'type': 'ping'}));
        }
      } catch (_) {
        // Socket error will be caught by stream listener
      }
    });
  }

  void _scheduleReconnect({
    String? baseUrl,
    String? token,
    String topic = '*',
  }) {
    if (_manualDisconnect || _isDisposed) return;
    _reconnectTimer?.cancel();

    // Exponential backoff: 2s, 4s, 8s, 16s, capped at 30s
    final delaySeconds = (1 << _reconnectAttempts).clamp(2, 30);
    _reconnectAttempts++;

    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (!_manualDisconnect && !_isDisposed) {
        connect(baseUrl: baseUrl, token: token, topic: topic);
      }
    });
  }

  void _cleanupSocket() {
    _pingTimer?.cancel();
    _socketSub?.cancel();
    _socketSub = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  /// Disconnect explicitly (e.g. on user logout)
  void disconnect() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _cleanupSocket();
    status.value = RealtimeStatus.disconnected;
    _reconnectAttempts = 0;
  }

  void dispose() {
    _isDisposed = true;
    disconnect();
    _eventsController.close();
    status.dispose();
  }

  static Uri _resolveWebSocketUri(String rawBaseUrl, String topic) {
    var cleanUrl = rawBaseUrl.trim();
    if (cleanUrl.endsWith('/')) {
      cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
    }

    if (cleanUrl.startsWith('https://')) {
      cleanUrl = 'wss://${cleanUrl.substring(8)}';
    } else if (cleanUrl.startsWith('http://')) {
      cleanUrl = 'ws://${cleanUrl.substring(7)}';
    } else if (!cleanUrl.startsWith('wss://') && !cleanUrl.startsWith('ws://')) {
      cleanUrl = 'wss://$cleanUrl';
    }

    final query = topic != '*' ? '?topic=$topic' : '';
    return Uri.parse('$cleanUrl/api/v1/realtime/ws$query');
  }
}
