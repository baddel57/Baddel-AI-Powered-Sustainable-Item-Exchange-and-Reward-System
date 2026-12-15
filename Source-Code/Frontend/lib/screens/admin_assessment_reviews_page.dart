import '../core/layout/app_toast.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/services/assessment_service.dart';

class AdminAssessmentReviewsPage extends StatefulWidget {
  final int? initialReviewId;
  final VoidCallback onChanged;

  const AdminAssessmentReviewsPage({
    super.key,
    this.initialReviewId,
    required this.onChanged,
  });

  @override
  State<AdminAssessmentReviewsPage> createState() =>
      _AdminAssessmentReviewsPageState();
}

class _AdminAssessmentReviewsPageState
    extends State<AdminAssessmentReviewsPage> {
  static const dark = Color(0xFF1F2937);
  static const green = Color(0xFF10B981);
  static const red = Color(0xFFEF4444);
  static const orange = Color(0xFFF59E0B);
  static const blue = Color(0xFF0EA5E9);

  static const statuses = {
    'all': 'All Reviews',
    'pending': 'Pending',
    'approved_good': 'Approved as Good',
    'approved_damaged': 'Approved as Damaged',
    'resubmission_required': 'New Images Required',
    'cancelled': 'Cancelled',
  };

  String _filter = 'all';

  late Future<List<Map<String, dynamic>>> _reviews;

  Future<Map<String, dynamic>>? _detail;

  int? _reviewId;

  bool _saving = false;

  final _search = TextEditingController();
  final _message = TextEditingController();

  final Map<String, Future<Uint8List>> _photos = {};

  @override
  void initState() {
    super.initState();

    _reviews = AssessmentService.getReviews();

    if (widget.initialReviewId != null) {
      _reviewId = widget.initialReviewId;
      _detail = AssessmentService.getReview(_reviewId!);
    }
  }

  @override
  void didUpdateWidget(covariant AdminAssessmentReviewsPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.initialReviewId != null &&
        widget.initialReviewId != oldWidget.initialReviewId) {
      _openReview(widget.initialReviewId!);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _message.dispose();
    _photos.clear();
    super.dispose();
  }

  String value(dynamic input, [String fallback = 'Not available']) {
    if (input == null || input.toString().trim().isEmpty) {
      return fallback;
    }

    return input.toString();
  }

  String percentage(dynamic input) {
    final number = double.tryParse(input.toString());

    if (number == null || number < 0 || number > 1) {
      return 'Not available';
    }

    return '${(number * 100).toStringAsFixed(1)}%';
  }

  String date(dynamic input) {
    final parsed = DateTime.tryParse(input.toString());

    if (parsed == null) return 'Not available';

    return parsed.toLocal().toString().split('.').first;
  }

  String statusLabel(dynamic input) {
    final status = value(input, '');

    return statuses[status] ?? status.replaceAll('_', ' ');
  }

  Color statusColor(dynamic status) {
    switch (status) {
      case 'pending':
        return orange;
      case 'approved_good':
        return green;
      case 'approved_damaged':
        return blue;
      case 'resubmission_required':
        return orange;
      case 'cancelled':
        return red;
      default:
        return dark;
    }
  }

  void _refresh() {
    setState(() {
      _reviews = AssessmentService.getReviews(status: _filter);

      if (_reviewId != null) {
        _detail = AssessmentService.getReview(_reviewId!);
      }

      _photos.clear();
    });
  }

  void _openReview(int id) {
    setState(() {
      _reviewId = id;
      _detail = AssessmentService.getReview(id);
      _message.clear();
      _photos.clear();
    });
  }

  void _back() {
    if (_saving) return;

    setState(() {
      _reviewId = null;
      _detail = null;
      _message.clear();
      _photos.clear();
      _reviews = AssessmentService.getReviews(status: _filter);
    });
  }

  void _notify(String message) {
    if (!mounted) return;

    AppToast.show(context, SnackBar(content: Text(message)), portal: 'admin');
  }

  Future<void> _saveDecision(
    int reviewId,
    String decision,
    String title,
  ) async {
    if (_saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: const Text(
          'Confirm this assessment decision? '
          'The user will receive a notification.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Go Back'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: decision == 'cancel' ? red : dark,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true || _saving) return;

    setState(() => _saving = true);

    try {
      await AssessmentService.saveDecision(
        reviewId: reviewId,
        decision: decision,
        adminMessage: _message.text,
      );

      if (!mounted) return;

      _message.clear();
      _refresh();

      widget.onChanged();

      _notify('Assessment decision saved successfully.');
    } catch (error) {
      if (mounted) {
        _notify(error.toString());
        _refresh();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _card(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: child,
    );
  }

  Widget _heading(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        title,
        style: const TextStyle(
          color: dark,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _field(String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 5),
          SelectableText(
            content,
            style: const TextStyle(color: dark, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _status(dynamic status) {
    final color = statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _loading() {
    return const Center(child: CircularProgressIndicator(color: dark));
  }

  Widget _error(Object? error) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value(error), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Try Again'),
          ),
        ],
      ),
    );
  }

  Widget _listPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search by furniture name, user name or ID',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF93C5FD)),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final entry in statuses.entries)
              FilterChip(
                label: Text(entry.value),
                selected: _filter == entry.key,
                showCheckmark: true,
                checkmarkColor: dark,
                selectedColor: const Color(0xFFDBEAFE),
                labelStyle: const TextStyle(color: dark, fontSize: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                side: BorderSide(
                  color: _filter == entry.key
                      ? Colors.transparent
                      : const Color(0xFFD1D5DB),
                ),
                onSelected: (_) {
                  setState(() {
                    _filter = entry.key;
                    _reviews = AssessmentService.getReviews(status: _filter);
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 20),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _reviews,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return _loading();
              }

              if (snapshot.hasError) {
                return _error(snapshot.error);
              }

              final query = _search.text.trim().toLowerCase();

              final records = (snapshot.data ?? []).where((item) {
                return [
                  item['review_id'],
                  item['furniture_title'],
                  item['user_name'],
                  item['user_email'],
                  item['category_name'],
                  item['ai_condition'],
                ].any(
                  (field) => value(field, '').toLowerCase().contains(query),
                );
              }).toList();

              if (records.isEmpty) {
                return const Center(
                  child: Text('No assessment reviews found.'),
                );
              }

              return ListView.builder(
                itemCount: records.length,
                itemBuilder: (context, index) {
                  final item = records[index];

                  final id = int.tryParse(item['review_id'].toString());

                  return _card(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Review #${value(id)}',
                              style: const TextStyle(
                                color: dark,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            _status(item['status']),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _field('Furniture', value(item['furniture_title'])),
                        _field('Submitted by', value(item['user_name'])),
                        _field('AI condition', value(item['ai_condition'])),
                        _field('Submitted on', date(item['created_at'])),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: dark,
                            ),
                            onPressed: id == null
                                ? null
                                : () => _openReview(id),
                            icon: const Icon(Icons.visibility_outlined),
                            label: const Text('View Assessment'),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _photo(int reviewId, int imageId) {
    final key = '$reviewId-$imageId';

    final future = _photos.putIfAbsent(
      key,
      () =>
          AssessmentService.getAdminPhoto(reviewId: reviewId, imageId: imageId),
    );

    return SizedBox(
      width: 220,
      height: 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: const Color(0xFFF8FAFC),
          child: FutureBuilder<Uint8List>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton.icon(
                    onPressed: () {
                      setState(() => _photos.remove(key));
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry image'),
                  ),
                );
              }

              if (!snapshot.hasData) {
                return _loading();
              }

              final bytes = snapshot.data!;

              return InkWell(
                onTap: () {
                  showDialog<void>(
                    context: context,
                    builder: (dialogContext) => Dialog(
                      child: SizedBox(
                        width: 900,
                        height: 650,
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: IconButton(
                                tooltip: 'Close image',
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                            Expanded(
                              child: InteractiveViewer(
                                maxScale: 5,
                                child: Center(
                                  child: Image.memory(
                                    bytes,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Center(child: Text('Image unavailable')),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _decisionButton(
    int id,
    String decision,
    String title,
    Color color,
    IconData icon,
  ) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      onPressed: _saving ? null : () => _saveDecision(id, decision, title),
      icon: Icon(icon),
      label: Text(title),
    );
  }

  Widget _detailPage() {
    return FutureBuilder<Map<String, dynamic>>(
      future: _detail,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading();
        }

        if (snapshot.hasError) {
          return _error(snapshot.error);
        }

        final data = snapshot.data!;

        final review = Map<String, dynamic>.from(data['review'] as Map);

        final images = data['images'] as List? ?? [];
        final history = data['history'] as List? ?? [];

        final id = _reviewId!;

        final reasons = review['review_reasons'];

        final pending = review['status'] == 'pending';

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: _saving ? null : _back,
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back to Assessment Reviews'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _heading('Assessment #$id'),
                  _status(review['status']),
                ],
              ),
              _card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heading('Submission Information'),
                    _field('Furniture', value(review['furniture_title'])),
                    _field(
                      'Description',
                      value(review['furniture_description']),
                    ),
                    _field('User', value(review['user_name'])),
                    _field('Email', value(review['user_email'])),
                    _field('Submitted on', date(review['created_at'])),
                  ],
                ),
              ),
              _card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heading('Submitted Images'),
                    const Text('Select a image to enlarge and inspect it.'),
                    const SizedBox(height: 16),
                    if (images.isEmpty) const Text('No images available.'),
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (final image in images)
                          if (int.tryParse(image['image_id'].toString()) !=
                              null)
                            _photo(id, int.parse(image['image_id'].toString())),
                      ],
                    ),
                  ],
                ),
              ),
              _card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heading('Original AI Assessment'),
                    _field('Detected category', value(review['detected_type'])),
                    _field(
                      'Category confidence',
                      percentage(review['confidence']),
                    ),
                    _field('AI condition', value(review['ai_condition'])),
                    _field(
                      'Damage evidence score',
                      percentage(review['damage_evidence_score']),
                    ),
                    _field('Quantity', value(review['quantity'])),
                    if (review['sofa_seats_estimate'] != null)
                      _field(
                        'Estimated sofa seats',
                        value(review['sofa_seats_estimate']),
                      ),
                    _field(
                      'Manual review required',
                      review['manual_review_required'] == true
                          ? 'Yes'
                          : review['manual_review_required'] == false
                          ? 'No'
                          : 'Not available',
                    ),
                    _field(
                      'Review reasons',
                      reasons is List && reasons.isNotEmpty
                          ? reasons
                                .map((reason) {
                                  if (reason is Map) {
                                    final code = reason['code']?.toString();
                                    final index = int.tryParse(
                                      reason['image']?.toString() ?? '',
                                    );

                                    final imageLabel =
                                        index != null && index >= 0
                                        ? 'Image ${index + 1}'
                                        : 'Submitted image';

                                    switch (code) {
                                      case 'IMAGE_UNCERTAIN':
                                        return '• $imageLabel: The AI could not confidently determine the furniture condition.';
                                      case 'S2_REVIEW':
                                        return '• $imageLabel: Manual condition review is required.';
                                      default:
                                        final message = reason['message']
                                            ?.toString()
                                            .trim();

                                        return message != null &&
                                                message.isNotEmpty
                                            ? '• $message'
                                            : '• Manual assessment review required.';
                                    }
                                  }

                                  return '• $reason';
                                })
                                .join('\n')
                          : 'No additional reasons provided.',
                    ),
                  ],
                ),
              ),
              if (pending)
                _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _heading('Administrative Decision'),
                      const Text(
                        'Review the images and AI assessment '
                        'before making a decision.',
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _message,
                        enabled: !_saving,
                        maxLength: 1000,
                        maxLines: 4,
                        decoration: InputDecoration(
                          labelText: 'Message to user (optional)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_saving) const LinearProgressIndicator(),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _decisionButton(
                            id,
                            'approve_good',
                            'Approve as Good',
                            green,
                            Icons.check_circle_outline,
                          ),
                          _decisionButton(
                            id,
                            'approve_damaged',
                            'Approve as Damaged',
                            blue,
                            Icons.check_circle_outline,
                          ),
                          _decisionButton(
                            id,
                            'request_new_photos',
                            'Request New Images',
                            orange,
                            Icons.camera_alt_outlined,
                          ),
                          _decisionButton(
                            id,
                            'cancel',
                            'Cancel Request',
                            red,
                            Icons.cancel_outlined,
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _heading('Administrative Decision'),
                      _field('Decision', statusLabel(review['status'])),
                      _field(
                        'Final condition',
                        value(review['final_condition']),
                      ),
                      _field('Reviewed by', value(review['admin_name'])),
                      _field('Message to user', value(review['admin_message'])),
                      _field('Reviewed on', date(review['reviewed_at'])),
                    ],
                  ),
                ),
              _card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _heading('Assessment History'),
                    if (history.isEmpty)
                      const Text('No review history available.'),
                    for (final item in history)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history, color: dark),
                        title: Text('Review #${value(item['review_id'])}'),
                        subtitle: Text(
                          '${statusLabel(item['status'])}\n'
                          '${date(item['created_at'])}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _saving
                            ? null
                            : () {
                                final previousId = int.tryParse(
                                  item['review_id'].toString(),
                                );

                                if (previousId != null) {
                                  _openReview(previousId);
                                }
                              },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: _reviewId == null ? _listPage() : _detailPage(),
    );
  }
}
