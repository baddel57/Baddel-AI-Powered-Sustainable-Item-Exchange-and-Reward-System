import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'api_service.dart';

class AssessmentService {
  static const String _adminEndpoint = '/admin-assessment-reviews';

  static Future<List<Map<String, dynamic>>> getReviews({
    String status = 'all',
  }) async {
    const allowedStatuses = [
      'all',
      'pending',
      'approved_good',
      'approved_damaged',
      'resubmission_required',
      'cancelled',
    ];

    if (!allowedStatuses.contains(status)) {
      throw const ApiException('Invalid assessment status.');
    }

    final response = await ApiService.get('$_adminEndpoint?status=$status');

    final dynamic records = response is Map ? response['reviews'] : response;

    if (records is! List) {
      throw const ApiException('Invalid assessment response.');
    }

    return records
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<int> getPendingCount() async {
    final reviews = await getReviews(status: 'pending');
    return reviews.length;
  }

  static Future<Map<String, dynamic>> getReview(int reviewId) async {
    _validateId(reviewId);

    final response = await ApiService.get('$_adminEndpoint/$reviewId');

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<Map<String, dynamic>> saveDecision({
    required int reviewId,
    required String decision,
    String? adminMessage,
  }) async {
    _validateId(reviewId);

    const allowedDecisions = [
      'approve_good',
      'approve_damaged',
      'request_new_photos',
      'cancel',
    ];

    if (!allowedDecisions.contains(decision)) {
      throw const ApiException('Invalid assessment decision.');
    }

    final message = adminMessage?.trim();

    if (message != null && message.length > 1000) {
      throw const ApiException('The message must not exceed 1000 characters.');
    }

    final response = await ApiService.patch(
      '$_adminEndpoint/$reviewId/decision',
      {
        'decision': decision,
        if (message != null && message.isNotEmpty) 'admin_message': message,
      },
    );

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<Uint8List> getAdminPhoto({
    required int reviewId,
    required int imageId,
  }) {
    _validateId(reviewId);
    _validateId(imageId);

    return _getPrivatePhoto('$_adminEndpoint/$reviewId/images/$imageId');
  }

  static Future<Uint8List> getUserArchivedPhoto({
    required int reviewId,
    required int imageId,
  }) {
    _validateId(reviewId);
    _validateId(imageId);

    return _getPrivatePhoto(
      '/furniture/assessment-review/$reviewId/images/$imageId',
    );
  }

  static Future<Uint8List> getAdminCollectionPhoto({
    required int requestId,
    required int imageId,
  }) {
    _validateId(requestId);
    _validateId(imageId);

    return _getPrivatePhoto('/admin-collections/$requestId/images/$imageId');
  }

  static Future<Uint8List> getPartnerPhoto({
    required int furnitureId,
    required int imageId,
  }) {
    _validateId(furnitureId);
    _validateId(imageId);

    return _getPrivatePhoto('/matches/furniture/$furnitureId/images/$imageId');
  }

  static Future<Uint8List> getFurniturePhoto({
    required int furnitureId,
    required int imageId,
  }) {
    _validateId(furnitureId);
    _validateId(imageId);

    return _getPrivatePhoto('/furniture/$furnitureId/images/$imageId');
  }

  static Future<Map<String, dynamic>> getUserReview(int reviewId) async {
    _validateId(reviewId);

    final response = await ApiService.get(
      '/furniture/assessment-review/$reviewId',
    );

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<List<Map<String, dynamic>>> getMyRequests() async {
    final response = await ApiService.get('/furniture/my-requests');

    final dynamic records = response is Map ? response['requests'] : response;

    if (records is! List) {
      throw const ApiException('Invalid furniture requests response.');
    }

    return records
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<Map<String, dynamic>> retryAssessment(int furnitureId) async {
    _validateId(furnitureId);

    final response = await ApiService.post(
      '/furniture/$furnitureId/retry-assessment',
      {},
    );

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<Map<String, dynamic>> analyzeFurniture(int furnitureId) async {
    _validateId(furnitureId);

    final response = await ApiService.post(
      '/furniture/$furnitureId/analyze',
      {},
      requestTimeout: const Duration(minutes: 10),
    );

    if (response is! Map) {
      throw const ApiException('Invalid assessment response.');
    }

    final result = Map<String, dynamic>.from(response);

    if (result['furniture'] is! Map ||
        result['assessment'] is! Map ||
        result['review_required'] is! bool) {
      throw const ApiException('Incomplete assessment response.');
    }

    return result;
  }

  static void _validateId(int id) {
    if (id <= 0 || id > 2147483647) {
      throw const ApiException('Invalid record ID.');
    }
  }

  static Future<Uint8List> _getPrivatePhoto(String endpoint) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw const ApiException('Please log in first.');
    }

    final token = await user.getIdToken();

    if (token == null || token.isEmpty) {
      throw const ApiException('Unable to authenticate.');
    }

    final client = http.Client();

    try {
      return await (() async {
        final request = http.Request(
          'GET',
          Uri.parse('${ApiService.baseUrl}$endpoint'),
        );

        request.headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': 'image/jpeg, image/png, image/webp',
        });

        final response = await client.send(request);

        if (response.statusCode != 200) {
          throw ApiException(
            'Unable to retrieve photograph.',
            statusCode: response.statusCode,
          );
        }

        final contentType = response.headers['content-type']
            ?.split(';')
            .first
            .trim()
            .toLowerCase();

        if (!['image/jpeg', 'image/png', 'image/webp'].contains(contentType)) {
          throw const ApiException('Unsupported photograph format.');
        }

        const maxBytes = 5 * 1024 * 1024;

        if ((response.contentLength ?? 0) > maxBytes) {
          throw const ApiException('Photograph exceeds size limit.');
        }

        final bytes = BytesBuilder(copy: false);

        await for (final chunk in response.stream) {
          if (bytes.length + chunk.length > maxBytes) {
            throw const ApiException('Photograph exceeds size limit.');
          }

          bytes.add(chunk);
        }

        if (bytes.length == 0) {
          throw const ApiException('Photograph is unavailable.');
        }

        if (response.contentLength != null &&
            response.contentLength != bytes.length) {
          throw const ApiException('Incomplete photograph download.');
        }

        return bytes.takeBytes();
      })().timeout(const Duration(seconds: 60));
    } finally {
      client.close();
    }
  }
}
