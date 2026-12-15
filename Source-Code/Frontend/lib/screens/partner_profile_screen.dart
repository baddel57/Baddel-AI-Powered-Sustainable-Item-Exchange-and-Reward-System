import '../core/layout/app_toast.dart';
import '../core/services/partner_service.dart';
import '../core/services/api_service.dart';
import '../core/services/support_service.dart';
import '../core/layout/responsive_layout.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class PartnerProfileScreen extends StatefulWidget {
  const PartnerProfileScreen({super.key});

  @override
  State<PartnerProfileScreen> createState() => _PartnerProfileScreenState();
}

class _PartnerProfileScreenState extends State<PartnerProfileScreen> {
  static const Color blue = Color(0xFF16A7E0);
  static const Color darkBlue = Color(0xFF087DB2);
  static const Color background = Color(0xFFF1F9FD);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color border = Color(0xFFE5E7EB);

  final FirebaseAuth auth = FirebaseAuth.instance;

  bool submitting = false;

  late final profileFuture = loadPartnerProfile();

  Future<Map<String, dynamic>> loadPartnerProfile() async {
    final p = await PartnerService.getPartner();

    final acceptedIds = (p['category_ids'] as List? ?? [])
        .map((id) => id.toString())
        .toSet();

    final categoryNames = <String>[];

    try {
      final categories = await ApiService.get('/categories');

      if (categories is List) {
        for (final category in categories) {
          if (category is Map &&
              acceptedIds.contains(category['category_id'].toString())) {
            categoryNames.add(category['category_name'].toString());
          }
        }
      }

      if (categoryNames.length != acceptedIds.length) {
        categoryNames.add('Some categories unavailable');
      }
    } catch (_) {
      categoryNames.add('Unable to load categories');
    }

    return {
      ...p,
      'businessName': p['company_name'],
      'contactName': p['contact_name'],
      'businessType': p['business_type'],
      'businessAddress': p['company_address'],
      'serviceArea': p['service_area'],
      'weeklyCapacity': p['weekly_capacity'],
      'minimumCondition': p['minimum_condition'],
      'furniturePurpose': p['furniture_purpose'],
      'categories': categoryNames,
      'email': p['email'] ?? auth.currentUser?.email,
    };
  }

  String get uid => auth.currentUser?.uid ?? '';

  String textValue(dynamic value) {
    if (value == null) return 'Not provided';

    if (value is List) {
      return value.isEmpty ? 'Not provided' : value.join(', ');
    }

    final text = value.toString().trim();

    return text.isEmpty ? 'Not provided' : text;
  }

  String dateValue(dynamic value) {
    if (value is Timestamp) {
      final date = value.toDate();

      return '${date.day}/${date.month}/${date.year}';
    }

    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date != null) {
      return '${date.day}/${date.month}/${date.year}';
    }
    return 'Pending timestamp';
  }

  void showMessage(String message) {
    if (!mounted) return;

    _showPortalToast(context, SnackBar(content: Text(message)));
  }

  Future<void> requestChanges(Map<String, dynamic> currentData) async {
    const fields = <String, String>{
      'company_name': 'Business Name',
      'contact_name': 'Contact Name',
      'company_address': 'Business Address',
      'service_area': 'Collection Areas',
      'weekly_capacity': 'Weekly Collection Capacity',
    };

    const profileKeys = <String, String>{
      'company_name': 'businessName',
      'contact_name': 'contactName',
      'company_address': 'businessAddress',
      'service_area': 'serviceArea',
      'weekly_capacity': 'weeklyCapacity',
    };

    String selected = 'company_name';
    String requested = '';
    String reason = '';
    String? error;
    bool saving = false;

    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, update) {
            final current = currentData[profileKeys[selected]];
            final numeric = selected == 'weekly_capacity';

            InputDecoration decoration(String label) {
              return InputDecoration(
                labelText: label,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: blue),
                ),
              );
            }

            return PopScope(
              canPop: !saving,
              child: AlertDialog(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                title: const Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: background,
                      child: Icon(Icons.edit_outlined, color: darkBlue),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Request Profile Changes',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          color: darkText,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline, color: darkBlue),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Your current profile will remain unchanged until Baddel Admin approves your request.',
                                  style: TextStyle(
                                    color: darkBlue,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'What would you like to change?',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          initialValue: selected,
                          isExpanded: true,
                          decoration: decoration('Select information'),
                          items: fields.entries.map((entry) {
                            return DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            );
                          }).toList(),
                          onChanged: saving
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  update(() {
                                    selected = value;
                                    requested = '';
                                    error = null;
                                  });
                                },
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Current ${fields[selected]}',
                                style: const TextStyle(
                                  color: grayText,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                textValue(current),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: darkText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          key: ValueKey(selected),
                          enabled: !saving,
                          keyboardType: numeric
                              ? TextInputType.number
                              : TextInputType.text,
                          decoration: decoration(
                            'Requested ${fields[selected]}',
                          ),
                          onChanged: (value) {
                            requested = value;
                          },
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          enabled: !saving,
                          maxLines: 3,
                          decoration: decoration('Reason for change'),
                          onChanged: (value) {
                            reason = value;
                          },
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ],
                        const SizedBox(height: 18),
                        const Row(
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              color: darkBlue,
                              size: 19,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Subject to administrator approval',
                                style: TextStyle(color: grayText, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => Navigator.pop(dialogContext, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: grayText),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 14,
                      ),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            final value = requested.trim();
                            final explanation = reason.trim();
                            final capacity = int.tryParse(value);

                            if (value.isEmpty || explanation.isEmpty) {
                              update(() {
                                error = 'Please enter the requested value and reason.';
                              });
                              return;
                            }

                            if (numeric &&
                                (capacity == null || capacity <= 0)) {
                              update(() {
                                error =
                                    'Please enter a valid positive capacity.';
                              });
                              return;
                            }

                            if (numeric
                                ? capacity == int.tryParse(current.toString())
                                : value == current?.toString().trim()) {
                              update(() {
                                error = 'Please enter a different value.';
                              });
                              return;
                            }

                            update(() {
                              saving = true;
                              error = null;
                            });

                            try {
                              await ApiService.post(
                                '/partners/change-requests',
                                {
                                  'requested_changes': {
                                    selected: numeric ? capacity : value,
                                  },
                                  'reason': explanation,
                                },
                              );

                              if (dialogContext.mounted) {
                                Navigator.pop(dialogContext, true);
                              }
                            } catch (e) {
                              if (!dialogContext.mounted) return;
                              update(() {
                                saving = false;
                                error = e.toString();
                              });
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Submit Request'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (submitted == true && mounted) {
      setState(() {});
      showMessage('Your request was sent for admin review.');
    }
  }

  Future<void> openHelpCenter() async {
    final subjectController = TextEditingController();
    final messageController = TextEditingController();

    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              Future<void> send() async {
                if (saving) return;

                final subject = subjectController.text.trim();
                final message = messageController.text.trim();

                if (subject.isEmpty || message.isEmpty) {
                  showMessage('Please enter a subject and message.');
                  return;
                }

                setDialogState(() => saving = true);

                try {
                  await SupportService.submitRequest(
                    subject: subject,
                    message: message,
                  );

                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }

                  if (mounted) {
                    setState(() {});
                  }
                  showMessage('Your message was sent to Baddel support.');
                } catch (error) {
                  showMessage('Could not send message: $error');

                  if (dialogContext.mounted) {
                    setDialogState(() => saving = false);
                  }
                }
              }

              return AlertDialog(
                title: const Text('Contact Baddel Admin'),
                content: SizedBox(
                  width: 500,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _dialogField(subjectController, 'Subject'),
                      _dialogField(
                        messageController,
                        'How can we help?',
                        maxLines: 5,
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: saving ? null : send,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: blue,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(saving ? 'Sending...' : 'Send Message'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      subjectController.dispose();
      messageController.dispose();
    }
  }

  Widget _dialogField(
    TextEditingController controller,
    String label, {
    bool number = false,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (uid.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Please log in to view your profile.')),
      );
    }

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: FutureBuilder<Map<String, dynamic>>(
                future: profileFuture,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Could not load profile: '
                        '${snapshot.error}',
                      ),
                    );
                  }

                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: blue),
                    );
                  }

                  final data = snapshot.data!;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 40),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: ResponsiveSections(
                          leftSections: const [0],
                          sections: [
                            [
                              _businessHeader(
                                textValue(data['businessName']),
                                textValue(data['businessType']),
                              ),
                              const SizedBox(height: 28),
                              _sectionTitle('Business Information'),
                              const SizedBox(height: 14),
                              _informationCard(data),
                              const SizedBox(height: 28),
                            ],
                            [
                              _sectionTitle('Collection Preferences'),
                              const SizedBox(height: 14),
                              _preferencesCard(data),
                              const SizedBox(height: 28),
                              _actionButton(
                                'Request Changes',
                                Icons.edit_outlined,
                                () => requestChanges(data),
                              ),
                              const SizedBox(height: 24),
                            ],
                            [
                              _sectionTitle('Change Request History'),
                              const SizedBox(height: 14),
                              _changeRequestHistory(),
                              const SizedBox(height: 28),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: darkText,
                ),
              ),
              const Expanded(
                child: Text(
                  'Partner Profile',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: darkText,
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
        ),
      ),
    );
  }

  Widget _businessHeader(String businessName, String businessType) {
    return Center(
      child: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: blue.withValues(alpha: .16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.storefront_rounded,
              color: darkBlue,
              size: 48,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            businessName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w700,
              color: darkText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            businessType,
            textAlign: TextAlign.center,
            style: const TextStyle(color: grayText, fontSize: 15),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: darkText,
      ),
    );
  }

  Widget _actionButton(String title, IconData icon, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: darkBlue,
          minimumSize: const Size(0, 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          backgroundColor: Colors.white,
          side: const BorderSide(color: blue),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Future<List<Map<String, dynamic>>> loadChangeRequests() async {
    final response = await ApiService.get('/partners/change-requests');
    return (response['change_requests'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Widget _changeRequestHistory() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: loadChangeRequests(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _notice(
            'Could not load change requests: '
            '${snapshot.error}',
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: blue));
        }

        final docs = snapshot.data!;
        if (docs.isEmpty) {
          return _notice(
            'You have not submitted any '
            'profile change requests.',
          );
        }

        return Column(
          children: docs.map((doc) {
            final data = doc;
            final status = textValue(data['status']).toLowerCase();

            final approved = status == 'approved';
            final rejected = status == 'rejected';

            return _historyCard(
              icon: approved
                  ? Icons.check_circle_outline
                  : rejected
                  ? Icons.cancel_outlined
                  : Icons.schedule_outlined,
              title: 'Profile Change Request',
              status: status,
              date: dateValue(data['created_at']),
              details: textValue(data['reason']),
              response: data['admin_response'] ?? data['review_message'],
            );
          }).toList(),
        );
      },
    );
  }

  Widget _historyCard({
    required IconData icon,
    required String title,
    required String status,
    required String date,
    required String details,
    required dynamic response,
  }) {
    final responseText = response?.toString().trim();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: _decoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: darkText,
                  ),
                ),
              ),
              Text(
                status.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: darkBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(details, style: const TextStyle(color: darkText)),
          const SizedBox(height: 8),
          Text(date, style: const TextStyle(color: grayText, fontSize: 12)),
          if (responseText != null && responseText.isNotEmpty) ...[
            const Divider(height: 24),
            const Text(
              'Admin Response',
              style: TextStyle(fontWeight: FontWeight.bold, color: darkBlue),
            ),
            const SizedBox(height: 6),
            Text(responseText),
          ],
        ],
      ),
    );
  }

  Widget _notice(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _decoration(),
      child: Text(message, style: const TextStyle(color: grayText)),
    );
  }

  Widget _informationCard(Map<String, dynamic> data) {
    return _card(
      children: [
        _ProfileRow(
          icon: Icons.business_outlined,
          title: 'Business Name',
          value: textValue(data['businessName']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.person_outline,
          title: 'Contact Person',
          value: textValue(data['contactName']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.email_outlined,
          title: 'Business Email',
          value: textValue(data['email']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.phone_outlined,
          title: 'Phone Number',
          value: textValue(data['phone']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.location_on_outlined,
          title: 'Collection Areas',
          value: textValue(data['serviceArea']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.place_outlined,
          title: 'Business Address',
          value: textValue(data['businessAddress']),
        ),
      ],
    );
  }

  Widget _preferencesCard(Map<String, dynamic> data) {
    return _card(
      children: [
        _ProfileRow(
          icon: Icons.local_shipping_outlined,
          title: 'Weekly Collection Capacity',
          value: textValue(data['weeklyCapacity']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.chair_outlined,
          title: 'Accepted Categories',
          value: textValue(data['categories']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.health_and_safety_outlined,
          title: 'Minimum Condition',
          value: textValue(data['minimumCondition']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.recycling_outlined,
          title: 'Furniture Purpose',
          value: textValue(data['furniturePurpose']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.local_shipping_rounded,
          title: 'Transportation Available',
          value: textValue(data['transportation']),
        ),
        _divider(),
        _ProfileRow(
          icon: Icons.warehouse_outlined,
          title: 'Storage Available',
          value: textValue(data['storage']),
        ),
      ],
    );
  }

  Widget _card({required List<Widget> children}) {
    return Container(
      decoration: _decoration(),
      child: Column(children: children),
    );
  }

  BoxDecoration _decoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: border),
    );
  }

  Widget _divider() {
    return const Divider(height: 1, indent: 24, endIndent: 24);
  }
}

class _ProfileRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _ProfileRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF7FC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: const Color(0xFF087DB2), size: 23),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF1A1D1F),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'partner');
}
