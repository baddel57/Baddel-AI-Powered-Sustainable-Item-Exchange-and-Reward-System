import 'api_service.dart';

class RewardsService {
  static Future<Map<String, dynamic>> getBalance() async {
    final response = await ApiService.get('/rewards/balance');
    return Map<String, dynamic>.from(response as Map);
  }

  static Future<int> getPoints() async {
    final balance = await getBalance();

    final points = int.tryParse(balance['available_balance'].toString());

    if (points == null) {
      throw const ApiException('Invalid reward balance.');
    }

    return points;
  }

  static Future<List<Map<String, dynamic>>> getTransactions({
    String type = 'all',
  }) async {
    if (!['all', 'earned', 'redeemed'].contains(type)) {
      throw const ApiException('Invalid transaction type.');
    }

    final response = await ApiService.get('/rewards/transactions?type=$type');

    return _readList(response);
  }

  static Future<Map<String, dynamic>> getAvailableRewards() async {
    final response = await ApiService.get('/rewards/available');

    return Map<String, dynamic>.from(response as Map);
  }

  static Future<List<Map<String, dynamic>>> getRedemptions() async {
    final response = await ApiService.get('/rewards/redemptions');

    return _readList(response);
  }

  static Future<Map<String, dynamic>> redeemReward(int rewardId) async {
    final response = await ApiService.post('/rewards/$rewardId/redeem', {});

    return Map<String, dynamic>.from(response as Map);
  }

  static List<Map<String, dynamic>> _readList(dynamic response) {
    if (response is! List) {
      throw const ApiException('Invalid rewards response.');
    }

    return response
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }
}
