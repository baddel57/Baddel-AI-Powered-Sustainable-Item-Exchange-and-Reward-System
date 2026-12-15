import 'package:flutter/services.dart';

import '../core/layout/responsive_layout.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/services/rewards_service.dart';

import 'home_screen.dart';
import 'profile_screen.dart';
import 'login_screen.dart';

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  late Future<Map<String, dynamic>> rewardsFuture;
  bool redeeming = false;

  @override
  void initState() {
    super.initState();
    rewardsFuture = loadRewards();
  }

  Future<Map<String, dynamic>> loadRewards() async {
    final results = await Future.wait([
      RewardsService.getAvailableRewards(),
      RewardsService.getTransactions(),
      RewardsService.getRedemptions(),
    ]);

    return {
      ...Map<String, dynamic>.from(results[0] as Map),
      'transactions': results[1],
      'redemptions': results[2],
    };
  }

  void refreshRewards() {
    if (!mounted) return;

    setState(() {
      rewardsFuture = loadRewards();
    });
  }

  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color lightBackground = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  void goHome(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  void goProfile(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  Future<void> goLogin(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  String formatPoints(int points) {
    return points.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }

  Widget howRewardsWork() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFEDF8F2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: green.withAlpha(100)),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: darkGreen,
        collapsedIconColor: darkGreen,
        leading: const Icon(Icons.info_outline_rounded, color: darkGreen),
        title: const Text(
          'How Rewards Work',
          style: TextStyle(color: darkGreen, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          '20 points = 1 SAR',
          style: TextStyle(color: darkGreen),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
        children: [
          const Text(
            'Earn reward points by giving your furniture '
            'a second life. Once your furniture is collected '
            'and verified by the admin, your points will be '
            'added to your wallet. You can exchange your '
            'points for available store vouchers.',
            style: TextStyle(color: darkText, height: 1.6, fontSize: 13),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Column(
              children: [
                Text(
                  'Reward Conversion Rate',
                  style: TextStyle(color: grayText, fontSize: 12),
                ),
                SizedBox(height: 8),
                Text(
                  '20 points = 1 SAR',
                  style: TextStyle(
                    color: darkGreen,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Table(
            border: TableBorder(
              horizontalInside: BorderSide(color: green.withAlpha(90)),
            ),
            children: [
              const TableRow(
                children: [
                  Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      'Voucher Value',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: darkGreen,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      'Required Points',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: darkGreen,
                      ),
                    ),
                  ),
                ],
              ),
              for (final amount in [5, 10, 15, 25, 50, 100])
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text('$amount SAR'),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text('${formatPoints(amount * 20)} points'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Example: If you have 750 points, you can redeem '
            'a 25 SAR voucher for 500 points and keep '
            'the remaining 250 points.',
            style: TextStyle(color: darkText, height: 1.5, fontSize: 13),
          ),
          const SizedBox(height: 12),
          const Text(
            'Points cannot be withdrawn as cash. '
            'Demo vouchers cannot be used at real stores.',
            style: TextStyle(color: grayText, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  String rewardTitle(Map<String, dynamic> reward) {
    if (reward['reward_type'] == 'sar_voucher') {
      return '${reward['voucher_value_sar']} SAR Voucher';
    }

    return reward['title'].toString();
  }

  String rewardDescription(Map<String, dynamic> reward) {
    if (reward['reward_type'] == 'sar_voucher') {
      final store = reward['store_name'] ?? 'Store';
      final days = reward['validity_days'] ?? 30;
      final demo = reward['is_demo'] == true;

      return '$store\nValid for $days days'
          '${demo ? '\nDemo voucher - no real monetary value' : ''}';
    }

    return reward['description']?.toString() ?? '';
  }

  String voucherDate(dynamic raw) {
    final date = DateTime.tryParse(raw?.toString() ?? '');

    if (date == null) return 'Not specified';

    final local = date.toLocal();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${local.day} ${months[local.month - 1]} '
        '${local.year}';
  }

  Future<void> copyVoucher(String code) async {
    if (code.trim().isEmpty) return;

    await Clipboard.setData(ClipboardData(text: code));

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Voucher code copied')));
  }

  Widget voucherCard(Map<String, dynamic> redemption) {
    final isSar = redemption['reward_type'] == 'sar_voucher';
    final isDemo = redemption['is_demo'] == true;
    final code = redemption['voucher_code']?.toString() ?? '';

    var status = redemption['voucher_status']?.toString() ?? 'issued';

    final expiry = DateTime.tryParse(
      redemption['expires_at']?.toString() ?? '',
    );

    if (status == 'issued' &&
        expiry != null &&
        !expiry.isAfter(DateTime.now())) {
      status = 'expired';
    }

    final statusLabel = switch (status) {
      'issued' => 'Issued',
      'used' => 'Used',
      'expired' => 'Expired',
      _ => 'Unavailable',
    };

    final statusColor = status == 'issued' ? darkGreen : grayText;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.confirmation_number_outlined,
                color: darkGreen,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isSar
                      ? '${redemption['voucher_value_sar']} SAR Voucher'
                      : redemption['reward_title'].toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: darkText,
                  ),
                ),
              ),
              Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          if (isSar) ...[
            const SizedBox(height: 10),
            Text(
              redemption['store_name']?.toString() ?? '',
              style: const TextStyle(color: darkGreen),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Points spent: ${redemption['points_spent']}',
            style: const TextStyle(color: grayText),
          ),
          const SizedBox(height: 5),
          Text(
            'Redeemed: ${voucherDate(redemption['redeemed_at'])}',
            style: const TextStyle(color: grayText),
          ),
          if (redemption['expires_at'] != null) ...[
            const SizedBox(height: 5),
            Text(
              'Expires: ${voucherDate(redemption['expires_at'])}',
              style: TextStyle(color: statusColor),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF8F2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    code,
                    style: const TextStyle(
                      color: darkGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy voucher code',
                  onPressed: code.isNotEmpty ? () => copyVoucher(code) : null,
                  icon: const Icon(
                    Icons.copy_rounded,
                    color: darkGreen,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          if (isDemo) ...[
            const SizedBox(height: 10),
            const Text(
              'Demo only - not redeemable at real stores.',
              style: TextStyle(color: grayText, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> showRewardDetails(
    BuildContext context, {
    required int rewardId,
    required String title,
    required String description,
    required bool canRedeem,
    required int cost,
    required int balance,
  }) async {
    if (redeeming) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(
          '$description\n\n'
          '${canRedeem && balance >= cost
              ? 'Redeem this reward for ${formatPoints(cost)} points?\n'
                    'Remaining balance: ${formatPoints(balance - cost)} points.'
              : balance < cost
              ? 'You need ${formatPoints(cost - balance)} more points.'
              : 'This reward is currently unavailable.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Close'),
          ),
          if (canRedeem && balance >= cost)
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Redeem'),
            ),
        ],
      ),
    );

    if (confirmed != true || !mounted || redeeming) return;

    setState(() => redeeming = true);

    try {
      final result = await RewardsService.redeemReward(rewardId);

      if (!mounted) return;

      final redemption = Map<String, dynamic>.from(result['redemption'] as Map);

      final voucher = redemption['voucher_code'].toString();

      refreshRewards();

      await showDialog<void>(
        context: this.context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reward Redeemed'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: darkGreen,
                size: 48,
              ),
              const SizedBox(height: 16),
              if (redemption['reward_type'] == 'sar_voucher') ...[
                Text(
                  '${redemption['voucher_value_sar']} SAR Voucher',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: darkGreen,
                    fontSize: 20,
                  ),
                ),
                Text(redemption['store_name']?.toString() ?? ''),
                const SizedBox(height: 10),
              ],
              if (redemption['expires_at'] != null)
                Text('Expires: ${voucherDate(redemption['expires_at'])}'),
              if (redemption['is_demo'] == true)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Demo voucher - not valid at real stores.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: grayText),
                  ),
                ),
              const Text('Your voucher code'),
              const SizedBox(height: 10),
              SelectableText(
                voucher,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: darkGreen,
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => copyVoucher(voucher),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy Code'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;

      refreshRewards();

      await showDialog<void>(
        context: this.context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Check Redemption'),
          content: Text(
            '$error\n\nCheck your voucher history before trying again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() => redeeming = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: lightBackground,
        body: Center(
          child: ElevatedButton(
            onPressed: () => goLogin(context),
            child: const Text('Please sign in'),
          ),
        ),
      );
    }

    return FutureBuilder<Map<String, dynamic>>(
      future: rewardsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: lightBackground,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load rewards: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Scaffold(
            backgroundColor: lightBackground,
            body: Center(child: CircularProgressIndicator(color: green)),
          );
        }

        final data = snapshot.data!;
        final points = int.parse(data['available_balance'].toString());

        final rewards = List<Map<String, dynamic>>.from(data['rewards']);

        final redemptions = List<Map<String, dynamic>>.from(
          data['redemptions'],
        );

        return Scaffold(
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Row(
                    children: [
                      _navItem(
                        icon: Icons.home_rounded,
                        text: 'Home',
                        onTap: () => goHome(context),
                      ),
                      _navItem(
                        icon: Icons.card_giftcard_rounded,
                        text: 'Rewards',
                        selected: true,
                        onTap: () {},
                      ),
                      _navItem(
                        icon: Icons.person_outline_rounded,
                        text: 'Profile',
                        onTap: () => goProfile(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          backgroundColor: lightBackground,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 35),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Rewards',
                              style: TextStyle(
                                color: darkText,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                              ),
                            ),

                            const SizedBox(height: 6),

                            const Text(
                              'Use your Baddel points to enjoy rewards.',
                              style: TextStyle(color: grayText, fontSize: 14),
                            ),

                            const SizedBox(height: 28),
                            ResponsiveSections(
                              leftSections: const [0, 2],
                              sections: [
                                [
                                  // REAL POINTS CARD
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF78C9A3),
                                          Color(0xFF5CAF82),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(26),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x242F6B52),
                                          blurRadius: 20,
                                          offset: Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          children: [
                                            Container(
                                              width: 46,
                                              height: 46,
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.20,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              child: const Icon(
                                                Icons.stars_rounded,
                                                color: Colors.white,
                                                size: 27,
                                              ),
                                            ),
                                            const SizedBox(width: 13),
                                            const Text(
                                              'Your Points',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),

                                        const SizedBox(height: 22),

                                        Text(
                                          formatPoints(points),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 42,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),

                                        const SizedBox(height: 5),

                                        const Text(
                                          'points available',
                                          style: TextStyle(
                                            color: Color(0xFFEAF8F1),
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Equivalent voucher value: '
                                          '${(points / 20).toStringAsFixed(2)} SAR',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 18),
                                  howRewardsWork(),
                                  const SizedBox(height: 30),
                                ],
                                [
                                  const Text(
                                    'Available Rewards',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 6),

                                  const Text(
                                    'Choose a reward to view its requirements.',
                                    style: TextStyle(
                                      color: grayText,
                                      fontSize: 13,
                                    ),
                                  ),

                                  const SizedBox(height: 18),

                                  if (rewards.isEmpty)
                                    const Text(
                                      'No rewards available right now.',
                                      style: TextStyle(color: grayText),
                                    ),

                                  for (final reward in rewards) ...[
                                    _rewardCard(
                                      icon: Icons.card_giftcard_rounded,
                                      title: rewardTitle(reward),
                                      description: rewardDescription(reward),
                                      cost: int.parse(
                                        reward['points_required'].toString(),
                                      ),
                                      balance: points,
                                      canRedeem: reward['can_redeem'] == true,
                                      onTap: () => showRewardDetails(
                                        context,
                                        rewardId: int.parse(
                                          reward['reward_id'].toString(),
                                        ),
                                        title: rewardTitle(reward),
                                        description: rewardDescription(reward),
                                        canRedeem: reward['can_redeem'] == true,
                                        cost: int.parse(
                                          reward['points_required'].toString(),
                                        ),
                                        balance: points,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                  ],

                                  const SizedBox(height: 30),
                                ],
                                [
                                  const Text(
                                    'My Vouchers',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  if (redemptions.isEmpty)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(24),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Column(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(16),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFE8F5EF),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons
                                                  .confirmation_number_outlined,
                                              color: darkGreen,
                                              size: 30,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          const Text(
                                            'No vouchers yet',
                                            style: TextStyle(
                                              color: darkText,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'Redeem your Baddel points to unlock rewards. Your redeemed vouchers will appear here.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: grayText,
                                              height: 1.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                  for (final redemption in redemptions)
                                    voucherCard(redemption),

                                  const SizedBox(height: 18),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // BOTTOM NAVIGATION
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _rewardCard({
    required IconData icon,
    required String title,
    required String description,
    required int cost,
    required int balance,
    required bool canRedeem,
    required VoidCallback onTap,
  }) {
    final unlocked = balance >= cost && canRedeem;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: const Color(0xFFEDF8F2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: darkGreen, size: 28),
            ),

            const SizedBox(width: 15),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: darkText,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    description,
                    style: const TextStyle(
                      color: grayText,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    unlocked
                        ? 'Available to redeem'
                        : balance < cost
                        ? '${cost - balance} more points needed'
                        : 'Currently unavailable',
                    style: TextStyle(
                      color: unlocked ? darkGreen : grayText,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 10),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF8F2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$cost pts',
                style: const TextStyle(
                  color: darkGreen,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _navItem({
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? green : const Color(0xFF9CA3AF),
                size: 25,
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  color: selected ? darkGreen : const Color(0xFF9CA3AF),
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
