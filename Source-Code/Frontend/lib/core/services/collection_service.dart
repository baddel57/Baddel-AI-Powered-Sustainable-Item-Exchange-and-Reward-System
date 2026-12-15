import 'api_service.dart';

class CollectionService {
  static Future<List<Map<String, dynamic>>> getRequests() async {
    final response = await ApiService.get('/collection-requests');

    if (response is! List) {
      throw const ApiException('Invalid collection response.');
    }

    return response
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<Map<String, dynamic>> getRequest(int requestId) async {
    final response = await ApiService.get('/collection-requests/$requestId');

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<dynamic> createRequest({
    required int furnitureId,
    required int addressId,
  }) {
    return ApiService.post('/collection-requests', {
      'furniture_id': furnitureId,
      'address_id': addressId,
    });
  }

  static Future<dynamic> cancelRequest(int requestId, String reason) {
    final value = reason.trim();

    if (value.isEmpty || value.length > 500) {
      throw const ApiException('Please enter a valid cancellation reason.');
    }

    return ApiService.patch('/collection-requests/$requestId/cancel', {
      'cancellation_reason': value,
    });
  }
}
