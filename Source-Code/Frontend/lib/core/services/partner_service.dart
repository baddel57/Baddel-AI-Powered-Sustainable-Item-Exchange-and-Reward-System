import 'api_service.dart';

class PartnerService {
  static Map<String, dynamic> _asMap(dynamic response) {
    if (response is! Map) {
      throw const ApiException('Invalid server response.');
    }

    return Map<String, dynamic>.from(response);
  }

  static List<Map<String, dynamic>> _asList(dynamic response) {
    if (response is! List) {
      throw const ApiException('Invalid server response.');
    }

    return response.map(_asMap).toList();
  }

  // Partner account information
  static Future<Map<String, dynamic>> getPartner() async {
    final response = _asMap(await ApiService.get('/partners/me'));

    return _asMap(response['partner']);
  }

  // Available furniture matches
  static Future<List<Map<String, dynamic>>> getMatches() async {
    return _asList(await ApiService.get('/matches'));
  }

  // Match history
  static Future<List<Map<String, dynamic>>> getMatchHistory() async {
    return _asList(await ApiService.get('/matches/history'));
  }

  // Accept a furniture match
  static Future<void> acceptMatch(int matchId) async {
    await ApiService.patch('/matches/$matchId/accept', {});
  }

  // Decline a furniture match
  static Future<void> declineMatch(int matchId) async {
    await ApiService.patch('/matches/$matchId/decline', {});
  }

  // Retrieve assigned collections
  static Future<List<Map<String, dynamic>>> getCollections() async {
    return _asList(await ApiService.get('/partner-collections'));
  }

  // Retrieve specific collection details
  static Future<Map<String, dynamic>> getCollection(int requestId) async {
    return _asMap(await ApiService.get('/partner-collections/$requestId'));
  }

  // Schedule or reschedule a collection
  static Future<void> scheduleCollection(
    int requestId,
    DateTime scheduledAt,
  ) async {
    if (!scheduledAt.isAfter(DateTime.now())) {
      throw const ApiException(
        'Please select a future collection date and time.',
      );
    }

    await ApiService.patch('/partner-collections/$requestId/schedule', {
      'scheduled_at': scheduledAt.toUtc().toIso8601String(),
    });
  }

  // Confirm completed collection
  static Future<void> confirmCollection(
    int requestId, {
    required String quality,
    required String notes,
  }) async {
    await ApiService.patch('/partner-collections/$requestId/collect', {
      'partner_quality': quality,
      'partner_inspection_notes': notes,
    });
  }
}
