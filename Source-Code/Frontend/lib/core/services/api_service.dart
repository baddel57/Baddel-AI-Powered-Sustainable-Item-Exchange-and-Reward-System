import 'package:http_parser/http_parser.dart';

import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api',
  );

  static const Duration timeout = Duration(seconds: 30);

  static Future<Map<String, String>> _headers({
    bool authenticated = true,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (authenticated) {
      final user = FirebaseAuth.instance.currentUser;

      if (user == null) {
        throw const ApiException('Please log in first.');
      }

      final token = await user.getIdToken();

      if (token == null || token.isEmpty) {
        throw const ApiException(
          'Unable to authenticate. Please log in again.',
        );
      }

      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  static Uri _uri(String endpoint) {
    final path = endpoint.startsWith('/') ? endpoint : '/$endpoint';

    return Uri.parse('$baseUrl$path');
  }

  static dynamic _handleResponse(http.Response response) {
    dynamic data;

    if (response.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        data = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }

    String message = 'Request failed.';

    if (data is Map) {
      message = (data['message'] ?? data['error'] ?? message).toString();
    }

    throw ApiException(message, statusCode: response.statusCode);
  }

  static Future<dynamic> _request(
    String method,
    String endpoint, {
    Map<String, dynamic>? body,
    bool authenticated = true,
    Duration? requestTimeout,
  }) async {
    try {
      final headers = await _headers(authenticated: authenticated);

      final request = http.Request(method, _uri(endpoint));

      request.headers.addAll(headers);

      if (body != null) {
        request.body = jsonEncode(body);
      }

      final client = http.Client();

      try {
        final response = await (() async {
          final streamedResponse = await client.send(request);
          return http.Response.fromStream(streamedResponse);
        })().timeout(requestTimeout ?? timeout);

        return _handleResponse(response);
      } finally {
        client.close();
      }
    } on TimeoutException {
      throw const ApiException('The server took too long to respond.');
    } on http.ClientException {
      throw const ApiException('Unable to connect to the Baddel server.');
    }
  }

  static Future<dynamic> get(String endpoint, {bool authenticated = true}) {
    return _request('GET', endpoint, authenticated: authenticated);
  }

  static Future<dynamic> post(
    String endpoint,
    Map<String, dynamic> body, {
    Duration? requestTimeout,
  }) {
    return _request(
      'POST',
      endpoint,
      body: body,
      requestTimeout: requestTimeout,
    );
  }

  static Future<dynamic> put(String endpoint, Map<String, dynamic> body) {
    return _request('PUT', endpoint, body: body);
  }

  static Future<dynamic> patch(String endpoint, Map<String, dynamic> body) {
    return _request('PATCH', endpoint, body: body);
  }

  static Future<dynamic> delete(String endpoint) {
    return _request('DELETE', endpoint);
  }

  static Future<dynamic> uploadImage(
    String endpoint, {
    required List<int> bytes,
    required String filename,
  }) async {
    if (bytes.isEmpty) {
      throw const ApiException('Please select an image.');
    }

    if (bytes.length > 5 * 1024 * 1024) {
      throw const ApiException('Image must not exceed 5 MB.');
    }

    final extension = filename.split('.').last.toLowerCase();

    if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
      throw const ApiException('Only JPG, PNG and WEBP are supported.');
    }

    final client = http.Client();

    try {
      final headers = await _headers();
      headers.remove('Content-Type');

      final request = http.MultipartRequest('POST', _uri(endpoint));

      request.headers.addAll(headers);

      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          bytes,
          filename: filename,
          contentType: MediaType(
            'image',
            extension == 'jpg' ? 'jpeg' : extension,
          ),
        ),
      );

      final response = await (() async {
        final streamed = await client.send(request);
        return http.Response.fromStream(streamed);
      })().timeout(const Duration(seconds: 120));

      return _handleResponse(response);
    } on TimeoutException {
      throw const ApiException('Image upload timed out.');
    } on http.ClientException {
      throw const ApiException('Unable to upload image.');
    } finally {
      client.close();
    }
  }

  static Future<dynamic> checkHealth() {
    return get('/health', authenticated: false);
  }

  static Future<dynamic> testAuthentication() {
    return get('/auth/test');
  }
}
