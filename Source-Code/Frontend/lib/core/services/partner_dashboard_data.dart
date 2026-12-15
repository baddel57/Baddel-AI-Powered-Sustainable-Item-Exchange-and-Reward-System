import 'partner_service.dart';
import 'notification_service.dart';

class PartnerDashboardData {
  static Future<List<PartnerRecord>> loadCollections() async =>
      (await PartnerService.getCollections()).map((m) => PartnerRecord(m['request_id'].toString(), {...m, 'title': m['furniture_title'], 'condition': m['ai_condition'], 'createdAt': m['created_at'], 'updatedAt': m['collected_at'] ?? m['updated_at']})).toList();
  static Future<List<PartnerRecord>> loadMatches() async =>
      (await PartnerService.getMatches()).map((m) => PartnerRecord(m['match_id'].toString(), {...m, 'condition': m['ai_condition']})).toList();
  static Future<List<PartnerRecord>> loadNotifications() async =>
      (await NotificationService.getNotifications()).map((m) => PartnerRecord(m['notification_id'].toString(), {...m, 'isRead': m['is_read'], 'type': m['notification_type'], 'createdAt': m['created_at'], 'supportRequestId': m['support_request_id']})).toList();
}

class PartnerRecord {
  final String id;
  final Map<String, dynamic> _data;
  const PartnerRecord(this.id, this._data);
  Map<String, dynamic> data() => _data;
}
