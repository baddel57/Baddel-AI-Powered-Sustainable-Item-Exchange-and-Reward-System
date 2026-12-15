import 'package:flutter/material.dart';

import 'home_screen.dart';

class SubmissionConfirmationScreen extends StatelessWidget {
  final String collectionMethod;

  const SubmissionConfirmationScreen({
    super.key,
    required this.collectionMethod,
  });

  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color background = Color(0xFFFAFBFC);

  void goHome(BuildContext context) {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const HomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool partnerCollection = collectionMethod == 'Partner Collection';

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 45, 24, 35),
              child: Column(
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: const BoxDecoration(
                      color: Color(0xFFDEF2E8),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: darkGreen,
                      size: 54,
                    ),
                  ),

                  const SizedBox(height: 28),

                  const Text(
                    'Submission Complete!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkText,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    partnerCollection
                        ? 'Your collection request has been submitted successfully. We will notify you when a collection partner is assigned.'
                        : 'Your item has been submitted. You can now prepare it for drop-off.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: grayText,
                      fontSize: 15,
                      height: 1.55,
                    ),
                  ),

                  const SizedBox(height: 32),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        _DetailRow(
                          icon: partnerCollection
                              ? Icons.local_shipping_outlined
                              : Icons.warehouse_outlined,
                          title: 'Collection Method',
                          value: collectionMethod,
                        ),

                        const SizedBox(height: 18),

                        const Divider(color: borderColor),

                        const SizedBox(height: 18),

                        const _DetailRow(
                          icon: Icons.schedule_rounded,
                          title: 'Status',
                          value: 'Pending',
                        ),

                        const SizedBox(height: 18),

                        const Divider(color: borderColor),

                        const SizedBox(height: 18),

                        const _DetailRow(
                          icon: Icons.stars_rounded,
                          title: 'Reward Points',
                          value: 'Confirmed after collection',
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF8F3),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFD7EDE2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          color: darkGreen,
                          size: 24,
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: Text(
                            partnerCollection
                                ? 'We will notify you when a collection partner is assigned to your item.'
                                : 'We will notify you with the next steps for completing your drop-off.',
                            style: const TextStyle(
                              color: Color(0xFF53615A),
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  SizedBox(
                    width: double.infinity,
                    height: 62,
                    child: ElevatedButton(
                      onPressed: () {
                        goHome(context);
                      },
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
                          Icon(Icons.home_outlined, size: 22),
                          SizedBox(width: 9),
                          Text(
                            'Back to Home',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    'Your final reward will be confirmed after the item is received and verified.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _DetailRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: const Color(0xFFEDF8F2),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(icon, color: const Color(0xFF2F6B52), size: 22),
        ),

        const SizedBox(width: 13),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 14),
          ),
        ),

        const SizedBox(width: 10),

        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFF1A1D1F),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
