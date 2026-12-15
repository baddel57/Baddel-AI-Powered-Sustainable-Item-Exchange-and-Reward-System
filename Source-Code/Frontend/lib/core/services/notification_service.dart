import 'api_service.dart';

class NotificationService {
  static Future<List<Map<String, dynamic>>> getNotifications({
    String status = 'all',
  }) async {
    if (!['all', 'read', 'unread'].contains(status)) {
      throw const ApiException('Invalid notification status.');
    }

    final response = await ApiService.get('/notifications?status=$status');

    if (response is! List) {
      throw const ApiException('Invalid notification response.');
    }

    return response
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  static Future<int> getUnreadCount() async {
    final response = await ApiService.get('/notifications/unread-count');

    final count = int.tryParse(response['unread_count'].toString());

    if (count == null) {
      throw const ApiException('Invalid unread count.');
    }

    return count;
  }

  static Future<Map<String, dynamic>> getNotification(
    int notificationId,
  ) async {
    final response = await ApiService.get('/notifications/$notificationId');

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<void> markAsRead(int notificationId) async {
    await ApiService.patch('/notifications/$notificationId/read', {});
  }

  static Future<void> markAllAsRead() async {
    await ApiService.patch('/notifications/read-all', {});
  }
}
