import '../core/layout/responsive_layout.dart';

import 'package:flutter/material.dart';

import 'delivery_selection_screen.dart';
import 'assessment_retry_screen.dart';
import 'submit_furniture_screen.dart';
import 'collection_requests_screen.dart';

class DetectionResultScreen extends StatelessWidget {
  final Map<String, dynamic>? result;

  const DetectionResultScreen({super.key, this.result});

  Map<String, dynamic> get assessment {
    final data = result?['assessment'];

    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Map<String, dynamic> get furniture {
    final data = result?['furniture'];

    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  String get detectedCategory {
    final category = assessment['detected_type']?.toString().trim();

    if (category == null || category.isEmpty) {
      return 'Not available';
    }

    return category[0].toUpperCase() + category.substring(1);
  }

  String get categoryConfidence {
    final confidence = double.tryParse(assessment['confidence'].toString());

    if (confidence == null ||
        !confidence.isFinite ||
        confidence < 0 ||
        confidence > 1) {
      return 'Not available';
    }

    return '${(confidence * 100).toStringAsFixed(1)}%';
  }

  String get condition => furniture['condition']?.toString() ?? 'Not available';

  String get damageEvidence {
    final score = double.tryParse(
      assessment['damage_evidence_score'].toString(),
    );

    if (score == null || !score.isFinite || score < 0 || score > 1) {
      return 'Not available';
    }

    return '${(score * 100).toStringAsFixed(1)}%';
  }

  String get quantity {
    final original = assessment['original_response'];

    if (original is Map && original['quantity'] != null) {
      return original['quantity'].toString();
    }

    return 'Not available';
  }

  String get rewardEstimate {
    if (!canContinue) return 'Pending';

    final minimum = int.tryParse(assessment['estimated_points_min'].toString());

    final maximum = int.tryParse(assessment['estimated_points_max'].toString());

    if (minimum == null ||
        maximum == null ||
        minimum <= 0 ||
        maximum < minimum) {
      return 'Pending';
    }

    return '$minimum - $maximum';
  }

  Widget estimatedRewardCard() {
    if (!canContinue || rewardEstimate == 'Pending') {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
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
            '$rewardEstimate points',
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

  bool get canContinue =>
      result?['review_required'] == false &&
      furniture['assessment_status'] == 'assessment_completed' &&
      furniture['status'] == 'analyzed' &&
      ['Good', 'Damaged'].contains(condition) &&
      assessment['manual_review_required'] == false &&
      assessment['condition'] == condition &&
      int.tryParse(furniture['furniture_id'].toString()) != null;

  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color background = Color(0xFFFAFBFC);

  void openRetry(BuildContext context) {
    final id = int.tryParse(furniture['furniture_id'].toString());

    if (!canContinue || id == null || id <= 0) return;

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (retryContext) => AssessmentRetryScreen(
          onTryAgain: () {
            Navigator.of(retryContext).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => SubmitFurnitureScreen(existingFurnitureId: id),
              ),
            );
          },
          onBackToRequests: () {
            final navigator = Navigator.of(retryContext);

            navigator.pop();
            navigator.pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => const CollectionRequestsScreen(),
              ),
            );
          },
        ),
      ),
    );
  }

  void continueToCollection(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DeliverySelectionScreen(
          furnitureId: int.parse(furniture['furniture_id'].toString()),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: const Text(
          'Analysis Result',
          style: TextStyle(
            color: darkText,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: darkText,
            size: 21,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 28, 22, 35),
                    child: Column(
                      children: [
                        Container(
                          width: 88,
                          height: 88,
                          decoration: const BoxDecoration(
                            color: Color(0xFFDEF2E8),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: darkGreen,
                            size: 48,
                          ),
                        ),

                        const SizedBox(height: 22),

                        Text(
                          canContinue
                              ? 'Analysis Complete!'
                              : 'Assessment Unavailable',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: darkText,
                            fontSize: 29,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 10),

                        Text(
                          canContinue
                              ? 'Here is what Baddel AI detected from your images.'
                              : 'A completed assessment is required before continuing.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: grayText,
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),

                        const SizedBox(height: 30),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Detected Item',
                                style: TextStyle(color: grayText, fontSize: 13),
                              ),

                              const SizedBox(height: 8),

                              Wrap(
                                children: [
                                  Icon(
                                    Icons.chair_outlined,
                                    color: darkGreen,
                                    size: 30,
                                  ),
                                  SizedBox(width: 12),
                                  Text(
                                    detectedCategory,
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 22),

                              const Divider(color: borderColor),

                              const SizedBox(height: 18),

                              _resultRow(
                                icon: Icons.auto_awesome_rounded,
                                title: 'Category Confidence',
                                value: categoryConfidence,
                              ),

                              const SizedBox(height: 20),

                              _resultRow(
                                icon: Icons.health_and_safety_outlined,
                                title: 'Condition',
                                value: condition,
                              ),
                              const SizedBox(height: 20),
                              _resultRow(
                                icon: Icons.analytics_outlined,
                                title: 'Damage Evidence Score',
                                value: damageEvidence,
                              ),
                              const SizedBox(height: 20),
                              _resultRow(
                                icon: Icons.inventory_2_outlined,
                                title: 'Quantity',
                                value: quantity,
                              ),
                              if (assessment['sofa_seats_estimate'] !=
                                  null) ...[
                                const SizedBox(height: 20),
                                _resultRow(
                                  icon: Icons.weekend_outlined,
                                  title: 'Estimated Sofa Seats',
                                  value: assessment['sofa_seats_estimate']
                                      .toString(),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF8F3),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFD7EDE2)),
                          ),
                          child: Column(
                            children: [
                              Wrap(
                                alignment: WrapAlignment.center,
                                children: [
                                  Icon(
                                    Icons.stars_rounded,
                                    color: darkGreen,
                                    size: 25,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Estimated Reward',
                                    style: TextStyle(
                                      color: darkGreen,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),

                              SizedBox(height: 15),

                              Text(
                                rewardEstimate,
                                style: TextStyle(
                                  color: darkGreen,
                                  fontSize: 36,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),

                              SizedBox(height: 4),

                              Text(
                                'Baddel Points',
                                style: TextStyle(color: grayText, fontSize: 14),
                              ),

                              SizedBox(height: 15),

                              Text(
                                'Your final points will be confirmed after the item is collected and verified.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: grayText,
                                  fontSize: 12,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (canContinue && rewardEstimate != 'Pending') ...[
                          const SizedBox(height: 20),
                          estimatedRewardCard(),
                        ],

                        const SizedBox(height: 28),

                        SizedBox(
                          width: double.infinity,
                          height: 62,
                          child: ElevatedButton(
                            onPressed: canContinue
                                ? () => continueToCollection(context)
                                : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shadowColor: const Color(0x332F6B52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: const Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                Text(
                                  'Continue',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 21),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        TextButton(
                          onPressed: canContinue
                              ? () => openRetry(context)
                              : null,
                          child: const Text(
                            'Try Again',
                            style: TextStyle(
                              color: grayText,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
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

  static Widget _resultRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFEDF8F2),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: darkGreen, size: 22),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: ResponsiveDetail(label: title, value: value),
        ),
      ],
    );
  }
}
