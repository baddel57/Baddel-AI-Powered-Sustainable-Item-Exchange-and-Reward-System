import '../core/layout/app_toast.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/services/support_service.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key, this.highlightedSupportRequestId});

  final String? highlightedSupportRequestId;

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  final _formKey = GlobalKey<FormState>();
  final _highlightedRequestKey = GlobalKey();
  bool _didScrollToRequest = false;
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();

  String _category = 'Collection Request';
  bool _isSubmitting = false;

  late Future<List<Map<String, dynamic>>> _requests;

  @override
  void initState() {
    super.initState();
    _requests = _loadRequests();
  }

  Future<List<Map<String, dynamic>>> _loadRequests() async {
    if (FirebaseAuth.instance.currentUser == null) {
      return [];
    }

    return SupportService.getRequests();
  }

  void _refreshRequests() {
    if (!mounted) return;

    setState(() {
      _requests = _loadRequests();
    });
  }

  String _requestSubject(Map<String, dynamic> data) {
    final subject = (data['subject'] ?? 'Support Request').toString();

    for (final category in _categories) {
      final prefix = '[$category] ';

      if (subject.startsWith(prefix)) {
        return subject.substring(prefix.length);
      }
    }

    return subject;
  }

  String _requestCategory(Map<String, dynamic> data) {
    final subject = (data['subject'] ?? '').toString();

    for (final category in _categories) {
      if (subject.startsWith('[$category] ')) {
        return category;
      }
    }

    return 'General Support';
  }

  final List<String> _categories = [
    'Collection Request',
    'Points & Rewards',
    'Account',
    'Technical Issue',
    'Other',
  ];

  final List<Map<String, String>> _faqs = [
    {
      'question': 'How do I submit furniture?',
      'answer':
          'Go to the Home page and tap Submit Furniture. '
          'Follow the steps to provide your item details '
          'and select a collection method.',
    },
    {
      'question': 'How can I track my collection request?',
      'answer':
          'Open Collection Requests on your Home page. '
          'You can view your submitted requests and their current status.',
    },
    {
      'question': 'When will I receive my points?',
      'answer':
          'Points will be awarded after the collection '
          'and verification process is completed. '
          'You can check your current balance on the Home page.',
    },
    {
      'question': 'What happens if my request is rejected?',
      'answer':
          'Your request status will show Rejected. '
          'You can contact support if you need clarification.',
    },
    {
      'question': 'How do I update my collection address?',
      'answer':
          'On the Home page, tap your location under '
          'your name to edit your saved address. '
          'Existing requests retain their submitted address.',
    },
  ];

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _showPortalToast(
        context,
        const SnackBar(content: Text('Please log in to contact support.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      await SupportService.submitRequest(
        subject: '[$_category] ${_subjectController.text.trim()}',
        message: _messageController.text.trim(),
      );

      if (!mounted) return;

      _subjectController.clear();
      _messageController.clear();

      setState(() {
        _category = 'Collection Request';
        _requests = _loadRequests();
      });

      _showPortalToast(
        context,
        const SnackBar(
          content: Text('Your support request was submitted!'),
          backgroundColor: darkGreen,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      _showPortalToast(
        context,
        SnackBar(content: Text('Could not submit request: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: darkText,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  String _formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();

    if (date == null) return 'Not available';

    return '${date.day}/${date.month}/${date.year}';
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'in_progress':
        return 'In Progress';
      case 'resolved':
        return 'Resolved';
      default:
        return 'Pending';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'in_progress':
        return const Color(0xFF2563EB);
      case 'resolved':
        return darkGreen;
      default:
        return const Color(0xFFBD820C);
    }
  }

  void _showRequestDetails(Map<String, dynamic> data) {
    final subject = _requestSubject(data);

    final category = _requestCategory(data);

    final message = (data['message'] ?? '').toString();

    final adminReply = (data['admin_response'] ?? '').toString();

    final status = (data['status'] ?? 'pending').toString();

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.support_agent_rounded, color: darkGreen),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Support Request',
                  style: TextStyle(
                    color: darkText,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject,
                    style: const TextStyle(
                      color: darkText,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    category,
                    style: const TextStyle(color: grayText, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Status: ${_statusLabel(status)}',
                    style: TextStyle(
                      color: _statusColor(status),
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Your Message',
                    style: TextStyle(
                      color: darkText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: SelectableText(
                      message,
                      style: const TextStyle(color: darkText, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'Reply from Baddel Support',
                    style: TextStyle(
                      color: darkGreen,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: adminReply.trim().isEmpty
                          ? background
                          : const Color(0xFFEAF8F1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: adminReply.trim().isEmpty ? borderColor : green,
                      ),
                    ),
                    child: SelectableText(
                      adminReply.trim().isEmpty
                          ? 'Our support team has not replied yet.'
                          : adminReply,
                      style: TextStyle(
                        color: adminReply.trim().isEmpty ? grayText : darkText,
                        height: 1.6,
                      ),
                    ),
                  ),
                  if (data['responded_at'] != null &&
                      adminReply.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Replied on ${_formatDate(data['responded_at'])}',
                      style: const TextStyle(color: grayText, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close', style: TextStyle(color: darkGreen)),
            ),
          ],
        );
      },
    );
  }

  // ==========================================
  // MY SUPPORT REQUESTS - BACKEND
  // ==========================================

  Widget _supportHistory() {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Text(
        'Please log in to view your support requests.',
        style: TextStyle(color: grayText),
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Could not load support history. '
              'Please check your connection.',
              style: TextStyle(color: grayText),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: green),
            ),
          );
        }

        final requests = snapshot.data!.toList();

        requests.sort((a, b) {
          final aTime =
              DateTime.tryParse(a['created_at']?.toString() ?? '')
                  ?.millisecondsSinceEpoch ??
              0;

          final bTime =
              DateTime.tryParse(b['created_at']?.toString() ?? '')
                  ?.millisecondsSinceEpoch ??
              0;

          return bTime.compareTo(aTime);
        });
        if (requests.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
            ),
            child: const Column(
              children: [
                Icon(Icons.history_rounded, color: green, size: 40),
                SizedBox(height: 10),
                Text(
                  'No support requests yet',
                  style: TextStyle(
                    color: darkText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Your submitted requests will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: grayText, fontSize: 13),
                ),
              ],
            ),
          );
        }

        return Column(
          children: requests.map((data) {
            final subject = _requestSubject(data);

            final category = _requestCategory(data);

            final status = (data['status'] ?? 'pending').toString();

            final adminReply = (data['admin_response'] ?? '').toString();

            final hasReply = adminReply.trim().isNotEmpty;

            final highlighted =
                widget.highlightedSupportRequestId != null &&
                data['support_id'].toString() ==
                    widget.highlightedSupportRequestId;

            if (highlighted && !_didScrollToRequest) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _didScrollToRequest) return;

                final target = _highlightedRequestKey.currentContext;
                if (target == null) return;

                _didScrollToRequest = true;

                Scrollable.ensureVisible(
                  target,
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeInOut,
                  alignment: 0.15,
                );
              });
            }

            return Padding(
              key: highlighted ? _highlightedRequestKey : null,
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _showRequestDetails(data),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: highlighted
                          ? const Color(0xFFEAF8F1)
                          : Colors.white,
                      border: Border.all(
                        color: highlighted ? darkGreen : borderColor,
                        width: highlighted ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.support_agent_rounded,
                              color: darkGreen,
                              size: 23,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                subject,
                                style: const TextStyle(
                                  color: darkText,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _statusColor(status)
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _statusLabel(status),
                                style: TextStyle(
                                  color: _statusColor(status),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          category,
                          style: const TextStyle(color: grayText, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Submitted: ${_formatDate(data['created_at'])}',
                          style: const TextStyle(color: grayText, fontSize: 12),
                        ),
                        const SizedBox(height: 13),
                        Row(
                          children: [
                            Icon(
                              hasReply
                                  ? Icons.mark_email_read_outlined
                                  : Icons.schedule_rounded,
                              color: hasReply ? darkGreen : grayText,
                              size: 17,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                hasReply
                                    ? 'Support has replied'
                                    : 'Waiting for a reply',
                                style: TextStyle(
                                  color: hasReply ? darkGreen : grayText,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Text(
                              'View Details',
                              style: TextStyle(
                                color: darkGreen,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 11,
                              color: darkGreen,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ==========================================
  // MAIN SCREEN
  // ==========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'Help & Support',
          style: TextStyle(color: darkText, fontWeight: FontWeight.bold),
        ),
        backgroundColor: background,
        surfaceTintColor: background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: darkText),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF8F1),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.support_agent_rounded,
                        size: 45,
                        color: darkGreen,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'How can we help?',
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Find answers to common questions '
                        'or send us a support request.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: grayText),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                _sectionTitle('Frequently Asked Questions'),

                const SizedBox(height: 14),

                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: _faqs.map((faq) {
                      return Material(
                        type: MaterialType.transparency,
                        child: ExpansionTile(
                          iconColor: darkGreen,
                          collapsedIconColor: grayText,
                          title: Text(
                            faq['question']!,
                            style: const TextStyle(
                              color: darkText,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            16,
                          ),
                          children: [
                            Text(
                              faq['answer']!,
                              style: const TextStyle(
                                color: grayText,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 32),

                // NEW: SUPPORT REQUEST HISTORY
                Row(
                  children: [
                    Expanded(child: _sectionTitle('My Support Requests')),
                    IconButton(
                      tooltip: 'Refresh support requests',
                      onPressed: _refreshRequests,
                      icon: const Icon(Icons.refresh_rounded, color: darkGreen),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                const Text(
                  'View your previous requests and '
                  'messages from Baddel Support.',
                  style: TextStyle(color: grayText, fontSize: 14),
                ),

                const SizedBox(height: 16),

                _supportHistory(),

                const SizedBox(height: 32),

                _sectionTitle('Contact Support'),

                const SizedBox(height: 8),

                const Text(
                  'Could not find your answer? '
                  'Send us a message.',
                  style: TextStyle(color: grayText, fontSize: 14),
                ),

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Category',
                          style: TextStyle(
                            color: darkText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          key: ValueKey(_category),
                          initialValue: _category,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: _categories.map((category) {
                            return DropdownMenuItem(
                              value: category,
                              child: Text(category),
                            );
                          }).toList(),
                          onChanged: _isSubmitting
                              ? null
                              : (value) {
                                  if (value != null) {
                                    setState(() {
                                      _category = value;
                                    });
                                  }
                                },
                        ),

                        const SizedBox(height: 18),

                        const Text(
                          'Subject',
                          style: TextStyle(
                            color: darkText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _subjectController,
                          enabled: !_isSubmitting,
                          maxLength: 120,
                          decoration: InputDecoration(
                            hintText: 'What do you need help with?',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Please enter a subject';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 14),

                        const Text(
                          'Message',
                          style: TextStyle(
                            color: darkText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _messageController,
                          enabled: !_isSubmitting,
                          maxLines: 5,
                          maxLength: 2000,
                          decoration: InputDecoration(
                            hintText: 'Describe your question or problem...',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Please enter your message';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 12),

                        SizedBox(
                          width: double.infinity,
                          height: 54,
                          child: ElevatedButton.icon(
                            onPressed: _isSubmitting ? null : _submitRequest,
                            icon: const Icon(Icons.send_rounded),
                            label: Text(
                              _isSubmitting
                                  ? 'Submitting...'
                                  : 'Submit Request',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
