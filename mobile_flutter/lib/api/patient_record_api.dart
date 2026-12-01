import 'dart:convert';

import 'package:http/http.dart' as http;

import '../services/session_service.dart';
import 'api_service.dart';

class PatientRecordApiException implements Exception {
  final int statusCode;
  final String message;

  const PatientRecordApiException({
    required this.statusCode,
    required this.message,
  });

  @override
  String toString() => 'PatientRecordApiException($statusCode): $message';
}

/// Patient-scoped records use the session bearer token, never a device key.
/// Failed requests propagate; no synthetic clinical records or AI replies.
class PatientRecordApi {
  final http.Client? _client;

  PatientRecordApi({http.Client? client}) : _client = client;

  Future<Map<String, dynamic>> _request(
    String method,
    String patientId,
    String suffix, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final base = await SessionService.getBaseUrl();
    final uri = Uri.parse(
      '$base/api/v1/patients/${Uri.encodeComponent(patientId)}/$suffix',
    ).replace(queryParameters: query);
    final response = await ApiService.authenticatedRequest((token) async {
      final client = _client ?? http.Client();
      try {
        final request = http.Request(method, uri)
          ..headers.addAll({
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          });
        if (body != null) request.body = jsonEncode(body);
        final streamed = await client
            .send(request)
            .timeout(const Duration(seconds: 40));
        return await http.Response.fromStream(
          streamed,
        ).timeout(const Duration(seconds: 40));
      } finally {
        if (_client == null) client.close();
      }
    });
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Error details may contain submitted medical fields. Use stable status
      // messages instead of echoing response bodies into UI/logs.
      throw PatientRecordApiException(
        statusCode: response.statusCode,
        message: switch (response.statusCode) {
          401 => 'Session expired',
          402 => 'Subscription required',
          403 => 'Access denied',
          404 => 'Record not found',
          409 => 'Record changed or unavailable',
          422 => 'Invalid input',
          429 => 'Too many requests',
          503 => 'Assistant unavailable',
          _ => 'Request failed',
        },
      );
    }
    if (response.body.isEmpty) return {};
    final result = jsonDecode(response.body);
    if (result is! Map<String, dynamic>) {
      throw const PatientRecordApiException(
        statusCode: 502,
        message: 'Invalid server response',
      );
    }
    return result;
  }

  Future<Map<String, dynamic>> fetchProfile(String patientId) =>
      _request('GET', patientId, 'profile');

  Future<void> addMeasurement(
    String patientId,
    Map<String, dynamic> values,
  ) async {
    await _request('POST', patientId, 'measurements', body: values);
  }

  Future<void> addAllergy(String patientId, Map<String, dynamic> values) async {
    await _request('POST', patientId, 'allergies', body: values);
  }

  Future<void> addAddress(String patientId, Map<String, dynamic> values) async {
    await _request('POST', patientId, 'addresses', body: values);
  }

  Future<void> deleteAddress(String patientId, String addressId) async {
    await _request('DELETE', patientId, 'addresses/$addressId');
  }

  Future<void> setPrimaryAddress(String patientId, String addressId) async {
    await _request('POST', patientId, 'addresses/$addressId/set-primary');
  }

  Future<void> updateRiskFactors(
    String patientId,
    Map<String, dynamic> values,
  ) async {
    await _request('PUT', patientId, 'risk-factors', body: values);
  }

  Future<Map<String, dynamic>> fetchAnalysis(
    String patientId, {
    required String language,
  }) => _request(
    'GET',
    patientId,
    'assistant/analysis',
    query: {'language': language},
  );

  Future<Map<String, dynamic>> explainAnalysis(
    String patientId, {
    required String language,
    required bool contextConsent,
  }) => _request(
    'POST',
    patientId,
    'assistant/analysis',
    body: {'language': language, 'context_consent': contextConsent},
  );

  Future<Map<String, dynamic>> sendChat(
    String patientId, {
    required String message,
    required String language,
    required List<Map<String, String>> history,
    required bool contextConsent,
  }) => _request(
    'POST',
    patientId,
    'assistant/chat',
    body: {
      'message': message,
      'language': language,
      'history': history,
      'context_consent': contextConsent,
    },
  );
}
