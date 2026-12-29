import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

String defaultApiBaseUrl() {
  const configured = String.fromEnvironment('API_BASE_URL');
  if (configured.isNotEmpty) return configured.replaceFirst(RegExp(r'/+$'), '');

  final host = kIsWeb
      ? 'http://localhost:8000'
      : defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:8000'
      : 'http://localhost:8000';
  return '$host/api/v1';
}

class ApiClient {
  ApiClient({required this.readToken, String? baseUrl, http.Client? client})
    : baseUrl = baseUrl ?? defaultApiBaseUrl(),
      _client = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() readToken;
  final http.Client _client;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _request('GET', path, query: query);

  Future<dynamic> post(String path, {Object? body}) =>
      _request('POST', path, body: body);

  /// Posts with a token that isn't saved as this device's session.
  Future<dynamic> postAs(String token, String path, {Object? body}) =>
      _request('POST', path, body: body, asToken: token);

  Future<dynamic> patch(String path, {Object? body}) =>
      _request('PATCH', path, body: body);

  Future<dynamic> put(String path, {Object? body}) =>
      _request('PUT', path, body: body);

  Future<dynamic> delete(String path) => _request('DELETE', path);

  Future<dynamic> _request(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    String? asToken,
  }) async {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath')
        .replace(queryParameters: query);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    final token = asToken ?? await readToken();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 204 || response.body.isEmpty) return null;

      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = decoded is Map<String, dynamic>
            ? decoded['detail']
            : null;
        throw ApiException(
          detail is String ? detail : 'That didn’t work. Please try again.',
          statusCode: response.statusCode,
        );
      }
      return decoded;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        'The connection is taking too long. Please try again.',
      );
    } on http.ClientException {
      throw const ApiException(
        'Can’t reach the marketplace. Check your connection and try again.',
      );
    } on FormatException {
      throw const ApiException(
        'We received an unexpected reply. Please try again.',
      );
    }
  }
}
