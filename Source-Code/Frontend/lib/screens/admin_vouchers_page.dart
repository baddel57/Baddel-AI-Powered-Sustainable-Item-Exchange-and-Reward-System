import 'package:flutter/material.dart';

import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';

class AdminVouchersPage extends StatefulWidget {
  const AdminVouchersPage({super.key});

  @override
  State<AdminVouchersPage> createState() => _AdminVouchersPageState();
}

class _AdminVouchersPageState extends State<AdminVouchersPage> {
  static const dark = Color(0xFF1F2937);
  static const charcoal = Color(0xFF1F2937);
  static const green = Color(0xFF10B981);
  static const orange = Color(0xFFF59E0B);
  static const gray = Color(0xFF64748B);
  static const borderColor = Color(0xFFE5E7EB);

  static const endpoint = '/admin-rewards';

  static const voucherValues = [5, 10, 15, 25, 50, 100];

  List<Map<String, dynamic>> rewards = [];

  bool loading = true;
  bool saving = false;

  String? error;
  String filter = 'all';

  @override
  void initState() {
    super.initState();
    loadRewards();
  }

  int number(dynamic value) {
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  void message(String text) {
    if (!mounted) return;

    AppToast.show(context, SnackBar(content: Text(text)), portal: 'admin');
  }

  Future<void> loadRewards() async {
    if (!mounted) return;

    setState(() {
      loading = true;
      error = null;
    });

    try {
      final response = await ApiService.get('$endpoint?status=all');

      if (response is! List) {
        throw const ApiException('Invalid rewards response.');
      }

      final items = response
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      if (!mounted) return;

      setState(() {
        rewards = items;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
        error = e.toString();
      });
    }
  }

  Future<void> applySavedReward(dynamic response) async {
    if (!mounted) return;

    if (response is! Map || response['reward'] is! Map) {
      await loadRewards();
      return;
    }

    final updated = Map<String, dynamic>.from(response['reward'] as Map);

    final id = number(updated['reward_id']);

    if (id <= 0) {
      await loadRewards();
      return;
    }

    setState(() {
      final index = rewards.indexWhere(
        (item) => number(item['reward_id']) == id,
      );

      if (index >= 0) {
        rewards[index] = updated;
      } else {
        rewards.insert(0, updated);
      }
    });
  }

  Future<void> editVoucher([Map<String, dynamic>? reward]) async {
    if (saving || loading) return;

    final editing = reward != null;

    var isSar = reward == null || reward['reward_type'] == 'sar_voucher';

    final title = TextEditingController(
      text: reward?['title']?.toString() ?? '',
    );

    final store = TextEditingController(
      text: reward?['store_name']?.toString() ?? '',
    );

    final description = TextEditingController(
      text: reward?['description']?.toString() ?? '',
    );

    final days = TextEditingController(
      text: reward?['validity_days']?.toString() ?? '30',
    );

    final discount = TextEditingController(
      text: reward?['discount_percentage']?.toString() ?? '10',
    );

    final points = TextEditingController(
      text: reward?['points_required']?.toString() ?? '100',
    );

    var amount = number(reward?['voucher_value_sar']);

    if (!voucherValues.contains(amount)) {
      amount = 5;
    }

    var active = reward?['is_active'] != false;

    final formKey = GlobalKey<FormState>();

    Map<String, dynamic>? payload;

    try {
      final dialogRoute = DialogRoute<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, refresh) {
              return AlertDialog(
                backgroundColor: Colors.white,
                title: Text(
                  editing ? 'Edit Reward' : 'Create Reward',
                  style: const TextStyle(
                    color: dark,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFormField(
                            controller: title,
                            maxLength: 150,
                            decoration: decoration('Reward title'),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Enter a title';
                              }

                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Reward Type',
                            style: TextStyle(
                              color: dark,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              ChoiceChip(
                                label: const Text('SAR Voucher'),
                                selected: isSar,
                                selectedColor: charcoal.withAlpha(35),
                                onSelected: (_) {
                                  refresh(() => isSar = true);
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Percentage Discount'),
                                selected: !isSar,
                                selectedColor: charcoal.withAlpha(35),
                                onSelected: (_) {
                                  refresh(() => isSar = false);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (isSar) ...[
                            TextFormField(
                              controller: store,
                              maxLength: 150,
                              decoration: decoration('Demo store name'),
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return 'Enter a store name';
                                }

                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Voucher Value',
                              style: TextStyle(
                                color: dark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final value in voucherValues)
                                  ChoiceChip(
                                    label: Text('$value SAR'),
                                    selected: amount == value,
                                    selectedColor: charcoal.withAlpha(35),
                                    onSelected: (_) {
                                      refresh(() {
                                        amount = value;
                                      });
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Automatically Calculated Points',
                                    style: TextStyle(color: gray, fontSize: 12),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${amount * 20} points',
                                    style: const TextStyle(
                                      color: charcoal,
                                      fontSize: 25,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Text(
                                    '20 points = 1 SAR',
                                    style: TextStyle(color: gray),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: days,
                              keyboardType: TextInputType.number,
                              decoration: decoration('Validity period (days)'),
                              validator: (value) {
                                final n = int.tryParse(value?.trim() ?? '');

                                if (n == null || n < 1 || n > 365) {
                                  return 'Enter 1 to 365 days';
                                }

                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Demo voucher only. Not valid at real stores.',
                              style: TextStyle(color: orange, fontSize: 12),
                            ),
                          ] else ...[
                            TextFormField(
                              controller: discount,
                              keyboardType: TextInputType.number,
                              decoration: decoration('Discount percentage'),
                              validator: (value) {
                                final n = int.tryParse(value?.trim() ?? '');

                                if (n == null || n < 1 || n > 100) {
                                  return 'Enter 1 to 100';
                                }

                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: points,
                              keyboardType: TextInputType.number,
                              decoration: decoration('Required points'),
                              validator: (value) {
                                final n = int.tryParse(value?.trim() ?? '');

                                if (n == null || n <= 0 || n > 2147483647) {
                                  return 'Enter valid points';
                                }

                                return null;
                              },
                            ),
                          ],
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: description,
                            maxLines: 3,
                            maxLength: 1000,
                            decoration: decoration('Description'),
                          ),
                          SwitchListTile(
                            activeThumbColor: Colors.white,
                            activeTrackColor: charcoal,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Active reward'),
                            subtitle: const Text('Available to eligible users'),
                            value: active,
                            onChanged: (value) {
                              refresh(() => active = value);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                    },
                    style: TextButton.styleFrom(foregroundColor: charcoal),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: charcoal,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      if (!formKey.currentState!.validate()) {
                        return;
                      }

                      final data = <String, dynamic>{
                        'title': title.text.trim(),
                        'description': description.text.trim(),
                        'is_active': active,
                        'reward_type': isSar ? 'sar_voucher' : 'percentage',
                      };

                      if (isSar) {
                        data.addAll({
                          'store_name': store.text.trim(),
                          'voucher_value_sar': amount,
                          'validity_days': int.parse(days.text.trim()),
                          'is_demo': true,
                        });
                      } else {
                        data.addAll({
                          'discount_percentage': int.parse(
                            discount.text.trim(),
                          ),
                          'points_required': int.parse(points.text.trim()),
                        });
                      }

                      Navigator.pop(dialogContext, data);
                    },
                    child: Text(editing ? 'Save Changes' : 'Create Voucher'),
                  ),
                ],
              );
            },
          );
        },
      );

      payload = await Navigator.of(
        context,
        rootNavigator: true,
      ).push(dialogRoute);

      await dialogRoute.completed;
    } finally {
      title.dispose();
      store.dispose();
      description.dispose();
      days.dispose();
      discount.dispose();
      points.dispose();
    }

    if (payload == null || !mounted || saving) return;

    setState(() => saving = true);

    try {
      dynamic response;

      if (editing) {
        final id = number(reward['reward_id']);

        if (id <= 0) {
          throw const ApiException('Invalid reward ID.');
        }

        response = await ApiService.patch('$endpoint/$id', payload);
      } else {
        response = await ApiService.post(endpoint, payload);
      }

      if (!mounted) return;

      message(
        editing
            ? 'Reward updated successfully'
            : 'Voucher created successfully',
      );

      await applySavedReward(response);
    } catch (e) {
      message('Unable to save reward: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> changeStatus(Map<String, dynamic> reward) async {
    if (saving || loading) return;

    final id = number(reward['reward_id']);

    if (id <= 0) {
      message('Invalid reward ID.');
      return;
    }

    final active = reward['is_active'] == true;

    final action = active ? 'Deactivate' : 'Activate';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$action Reward'),
        content: Text(
          active
              ? 'This reward will no longer be available '
                    'for new redemptions. Previously issued '
                    'vouchers will remain unchanged.'
              : 'This reward will become available '
                    'to eligible users.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: active ? orange : green,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted || saving) return;

    setState(() => saving = true);

    try {
      final response = await ApiService.patch(
        '$endpoint/$id/${active ? 'deactivate' : 'activate'}',
        {},
      );

      if (!mounted) return;

      message(active ? 'Reward deactivated' : 'Reward activated');

      await applySavedReward(response);
    } catch (e) {
      message('Unable to update reward: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  InputDecoration decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget summaryCard(String label, int count, IconData icon, Color color) {
    return Container(
      width: 180,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 27),
          const SizedBox(height: 12),
          Text(
            '$count',
            style: const TextStyle(
              color: dark,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(label, style: const TextStyle(color: gray, fontSize: 13)),
        ],
      ),
    );
  }

  Widget rewardCard(Map<String, dynamic> reward) {
    final isSar = reward['reward_type'] == 'sar_voucher';

    final active = reward['is_active'] == true;

    final demo = reward['is_demo'] == true;

    final amount = number(reward['voucher_value_sar']);

    final cost = number(reward['points_required']);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: charcoal.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.confirmation_number_outlined,
                  color: charcoal,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reward['title']?.toString() ?? 'Reward',
                      style: const TextStyle(
                        color: dark,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      isSar
                          ? reward['store_name']?.toString() ?? 'Store'
                          : 'Percentage reward',
                      style: const TextStyle(color: gray),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: (active ? green : gray).withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  active ? 'Active' : 'Inactive',
                  style: TextStyle(
                    color: active ? green : gray,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              Text(
                isSar
                    ? '$amount SAR'
                    : '${reward['discount_percentage']}% discount',
                style: const TextStyle(
                  color: charcoal,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              Text(
                '$cost points required',
                style: const TextStyle(
                  color: dark,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isSar)
                Text(
                  'Valid for ${reward['validity_days']} days',
                  style: const TextStyle(color: gray),
                ),
              if (demo)
                const Text('Demo voucher', style: TextStyle(color: orange)),
            ],
          ),
          if ((reward['description']?.toString() ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              reward['description'].toString(),
              style: const TextStyle(color: gray, height: 1.5),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(color: borderColor),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: saving ? null : () => editVoucher(reward),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit'),
                style: OutlinedButton.styleFrom(foregroundColor: charcoal),
              ),
              OutlinedButton.icon(
                onPressed: saving ? null : () => changeStatus(reward),
                icon: Icon(
                  active
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                label: Text(active ? 'Deactivate' : 'Activate'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: active ? orange : green,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: charcoal));
    }

    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: orange, size: 36),
            const SizedBox(height: 12),
            Text(error!),
            TextButton(onPressed: loadRewards, child: const Text('Try Again')),
          ],
        ),
      );
    }

    final activeCount = rewards
        .where((item) => item['is_active'] == true)
        .length;

    final sarCount = rewards
        .where((item) => item['reward_type'] == 'sar_voucher')
        .length;

    final visible = rewards.where((item) {
      if (filter == 'active') {
        return item['is_active'] == true;
      }

      if (filter == 'inactive') {
        return item['is_active'] != true;
      }

      if (filter == 'sar_voucher') {
        return item['reward_type'] == 'sar_voucher';
      }

      if (filter == 'percentage') {
        return item['reward_type'] == 'percentage';
      }

      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 28),
      children: [
        const Text(
          'Manage Store Vouchers',
          style: TextStyle(
            color: dark,
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Create and manage rewards available to Baddel users.',
          style: TextStyle(color: gray),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            summaryCard(
              'Total Rewards',
              rewards.length,
              Icons.card_giftcard_outlined,
              charcoal,
            ),
            summaryCard(
              'Active Rewards',
              activeCount,
              Icons.check_circle_outline,
              green,
            ),
            summaryCard(
              'SAR Vouchers',
              sarCount,
              Icons.confirmation_number_outlined,
              orange,
            ),
          ],
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reward Conversion Rate',
                style: TextStyle(color: dark, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text(
                '20 points = 1 SAR',
                style: TextStyle(
                  color: charcoal,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'SAR voucher costs are calculated automatically. '
                'All new SAR vouchers are demonstration vouchers.',
                style: TextStyle(color: gray, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: saving ? null : () => editVoucher(),
              style: ElevatedButton.styleFrom(
                backgroundColor: charcoal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create Voucher'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in const {
              'all': 'All Rewards',
              'active': 'Active',
              'inactive': 'Inactive',
              'sar_voucher': 'SAR Vouchers',
              'percentage': 'Percentage Discounts',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: filter == entry.key,
                selectedColor: charcoal.withAlpha(35),
                onSelected: (_) {
                  setState(() => filter = entry.key);
                },
              ),
          ],
        ),
        const SizedBox(height: 20),
        if (saving) const LinearProgressIndicator(color: charcoal),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text('No rewards found.', style: TextStyle(color: gray)),
            ),
          ),
        for (final reward in visible) rewardCard(reward),
      ],
    );
  }
}
