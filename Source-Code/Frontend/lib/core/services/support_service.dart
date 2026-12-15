import 'api_service.dart';

class SupportService {
  static Future<List<Map<String, dynamic>>> getRequests({
    String status = 'all',
  }) async {
    final response = await ApiService.get('/support?status=$status');

    if (response is! List) {
      throw const ApiException('Invalid support response.');
    }

    return response
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<Map<String, dynamic>> getRequest(int supportId) async {
    final response = await ApiService.get('/support/$supportId');

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<dynamic> submitRequest({
    required String subject,
    required String message,
  }) {
    return ApiService.post('/support', {
      'subject': subject.trim(),
      'message': message.trim(),
    });
  }
}
