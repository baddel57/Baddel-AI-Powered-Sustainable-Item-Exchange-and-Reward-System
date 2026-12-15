import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/services/assessment_service.dart';

class AssessmentRequestDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> request;
  final VoidCallback? onTryAgain;
  final VoidCallback? onContinue;
  final VoidCallback? onResume;

  const AssessmentRequestDetailsScreen({
    super.key,
    required this.request,
    this.onTryAgain,
    this.onContinue,
    this.onResume,
  });

  @override
  State<AssessmentRequestDetailsScreen> createState() =>
      _AssessmentRequestDetailsScreenState();
}

class _AssessmentRequestDetailsScreenState
    extends State<AssessmentRequestDetailsScreen> {
  static const green = Color(0xFF7DC9A3);
  static const darkGreen = Color(0xFF2F6B52);
  static const buttonGreen = Color(0xFF79C9A3);
  static const darkText = Color(0xFF1A1D1F);
  static const grayText = Color(0xFF6B7280);
  static const background = Color(0xFFFAFBFC);

  final Map<String, Future<Uint8List>> imageCache = {};

  Map<String, dynamic> get data => widget.request;

  Map<String, dynamic> get assessment {
    final value = data['original_response'] ?? data['previous_review_response'];

    return value is Map
        ? Map<String, dynamic>.from(value)
        : <String, dynamic>{};
  }

  Map<String, dynamic> get furniture {
    final value = assessment['furniture'];

    return value is Map
        ? Map<String, dynamic>.from(value)
        : <String, dynamic>{};
  }

  String? percentage(dynamic value) {
    final number = double.tryParse(value.toString());

    if (number == null || !number.isFinite || number < 0 || number > 1) {
      return null;
    }

    return '${(number * 100).toStringAsFixed(1)}%';
  }

  String? categoryLabel(dynamic value) {
    final category = value?.toString().trim().toLowerCase();

    switch (category) {
      case 'chair':
        return 'Chair';
      case 'sofa':
        return 'Sofa';
      case 'table':
        return 'Table';
      default:
        return null;
    }
  }

  Widget resultRow(String label, dynamic value) {
    if (value == null || value.toString().trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: grayText, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.toString(),
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: darkText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> imageRecords(dynamic value) {
    if (value is! List) return [];

    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Widget imageTile(Map<String, dynamic> image, bool archived) {
    final furnitureId = int.tryParse(data['furniture_id'].toString());

    final imageId = int.tryParse(image['image_id'].toString());

    final reviewId = archived
        ? int.tryParse(
            (image['review_id'] ??
                    data['previous_review_id'] ??
                    data['assessment_review_id'])
                .toString(),
          )
        : null;

    if (imageId == null ||
        imageId <= 0 ||
        (archived && (reviewId == null || reviewId <= 0)) ||
        (!archived && (furnitureId == null || furnitureId <= 0))) {
      return const SizedBox.shrink();
    }

    final key = '${reviewId ?? 'current'}:$imageId';

    final future = imageCache.putIfAbsent(
      key,
      () => archived
          ? AssessmentService.getUserArchivedPhoto(
              reviewId: reviewId!,
              imageId: imageId,
            )
          : AssessmentService.getFurniturePhoto(
              furnitureId: furnitureId!,
              imageId: imageId,
            ),
    );

    return SizedBox(
      width: 190,
      height: 155,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: FutureBuilder<Uint8List>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () {
                    setState(() => imageCache.remove(key));
                  },
                  child: const Text('Retry image'),
                ),
              );
            }

            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: green),
              );
            }

            final bytes = snapshot.data!;

            return InkWell(
              onTap: () {
                showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    child: InteractiveViewer(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                );
              },
              child: Image.memory(bytes, fit: BoxFit.cover),
            );
          },
        ),
      ),
    );
  }

  Widget estimatedRewardCard() {
    final status = data['assessment_status']?.toString();

    if (!['assessment_completed', 'review_approved'].contains(status)) {
      return const SizedBox.shrink();
    }

    final minimum = int.tryParse(data['estimated_points_min'].toString());

    final maximum = int.tryParse(data['estimated_points_max'].toString());

    if (minimum == null ||
        maximum == null ||
        minimum <= 0 ||
        maximum < minimum) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFEDF8F2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: green.withAlpha(100)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.stars_rounded, color: darkGreen, size: 26),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Estimated Reward',
                  style: TextStyle(
                    color: darkGreen,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$minimum - $maximum points',
            style: const TextStyle(
              color: darkGreen,
              fontSize: 27,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your final points will be confirmed after furniture collection and admin verification.',
            style: TextStyle(color: grayText, fontSize: 13, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget actionButton() {
    final action = data['next_action']?.toString();

    String? label;
    VoidCallback? callback;

    switch (action) {
      case 'try_again':
        label = 'Try Again';
        callback = widget.onTryAgain;
        break;

      case 'continue_request':
        label = 'Continue Request';
        callback = widget.onContinue;
        break;

      case 'continue_upload':
        label = 'Continue Submission';
        callback = widget.onResume;
        break;
    }

    if (label == null || callback == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: ElevatedButton(
          onPressed: callback,
          style: ElevatedButton.styleFrom(
            backgroundColor: buttonGreen,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentImages = imageRecords(data['images']);
    final archivedImages = imageRecords(data['archived_images']);

    final useArchived = currentImages.isEmpty;
    final images = useArchived ? archivedImages : currentImages;

    final status = data['assessment_status']?.toString();

    final showAssessment =
        assessment.isNotEmpty || data['ai_condition'] != null;

    final category = categoryLabel(
      furniture['category'] ?? data['detected_type'],
    );

    final message = data['admin_message']?.toString().trim();

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: darkText,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: const Text(
          'Request Details',
          style: TextStyle(
            color: darkText,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 750),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (images.isNotEmpty) ...[
                  Text(
                    useArchived
                        ? 'Previous Submitted Images'
                        : 'Submitted Images',
                    style: const TextStyle(
                      color: darkText,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final image in images) imageTile(image, useArchived),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],

                if (showAssessment) ...[
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data['original_response'] == null &&
                                  data['previous_review_response'] != null
                              ? 'Previous AI Assessment'
                              : 'AI Assessment',
                          style: const TextStyle(
                            color: darkText,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),

                        resultRow('Furniture Category', category),

                        resultRow(
                          'Category Confidence',
                          percentage(
                            furniture['category_confidence'] ??
                                data['confidence'],
                          ),
                        ),

                        resultRow('Quantity', assessment['quantity']),

                        resultRow(
                          'Condition',
                          assessment['condition'] ?? data['ai_condition'],
                        ),

                        resultRow(
                          'Damage Evidence Score',
                          percentage(
                            assessment['damage_evidence_score'] ??
                                data['damage_evidence_score'],
                          ),
                        ),

                        if (category == 'Sofa')
                          resultRow(
                            'Estimated Sofa Seats',
                            furniture['sofa_seats_estimate'] ??
                                data['sofa_seats_estimate'],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                if (showAssessment) estimatedRewardCard(),

                if (status == 'pending_review')
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                      'Your furniture is under review.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: grayText),
                    ),
                  ),

                if (status == 'review_approved')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Text(
                      'Approved as ${data['final_condition'] ?? data['condition']}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: darkGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                if (status == 'resubmission_required')
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                      'New images required.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: grayText),
                    ),
                  ),

                if (status == 'review_cancelled')
                  const Padding(
                    padding: EdgeInsets.only(bottom: 20),
                    child: Text(
                      'Request cancelled.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: grayText),
                    ),
                  ),

                if (message != null && message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Text(
                      message,
                      style: const TextStyle(color: grayText, height: 1.5),
                    ),
                  ),

                actionButton(),

                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: buttonGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: const Text('Back to My Requests'),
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
