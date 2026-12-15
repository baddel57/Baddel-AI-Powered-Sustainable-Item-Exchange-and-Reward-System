import 'package:flutter/material.dart';

class AssessmentUnderReviewScreen extends StatelessWidget {
  final VoidCallback? onViewDetails;
  final bool openedFromRequests;

  const AssessmentUnderReviewScreen({
    super.key,
    this.onViewDetails,
    this.openedFromRequests = false,
  });

  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFFAFBFC);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDEF2E8),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.fact_check_outlined,
                      color: darkGreen,
                      size: 54,
                    ),
                  ),

                  const SizedBox(height: 28),

                  const Text(
                    'Your Furniture Is Under Review',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkText,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    'We need a little more time to accurately assess '
                    'your furniture. Your submission has been forwarded '
                    'to our review team.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: grayText,
                      fontSize: 15,
                      height: 1.6,
                    ),
                  ),

                  const SizedBox(height: 24),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4DB),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          color: Color(0xFFBD820C),
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Awaiting Review',
                          style: TextStyle(
                            color: Color(0xFFBD820C),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    "We'll notify you once the review is complete.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkGreen,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 14),

                  const Text(
                    'Thank you for your patience and for choosing Baddel!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: grayText,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 36),

                  if (onViewDetails != null) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 58,
                      child: OutlinedButton.icon(
                        onPressed: onViewDetails,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text(
                          'View Submitted Images and Assessment',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: darkGreen,
                          side: const BorderSide(color: darkGreen),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  SizedBox(
                    width: double.infinity,
                    height: 62,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        if (openedFromRequests) {
                          Navigator.of(context).pop();
                        } else {
                          Navigator.of(context)
                              .popUntil((route) => route.isFirst);
                        }
                      },
                      icon: Icon(
                        openedFromRequests
                            ? Icons.arrow_back
                            : Icons.home_outlined,
                      ),
                      label: Text(
                        openedFromRequests
                            ? 'Back to Active Requests'
                            : 'Back to Home',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        elevation: 2,
                        shadowColor: const Color(0x332F6B52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
