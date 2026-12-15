import 'package:flutter/material.dart';

import '../core/layout/responsive_layout.dart';
import 'login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int currentStep = 0;

  final List<Map<String, dynamic>> steps = [
    {
      'icon': Icons.camera_alt_outlined,
      'title': 'Show Us Your Item',
      'description': "Take 2–3 photos of your item from different angles. Baddel's AI analyzes the images to identify the item and its visible condition.",
    },
    {
      'icon': Icons.eco_outlined,
      'title': 'Get an Estimated Reward',
      'description': "After AI analysis, you'll see the item type, visible condition, and a possible range of reward points. Your final points are confirmed after collection.",
    },
    {
      'icon': Icons.card_giftcard_rounded,
      'title': 'Get Collected & Earn',
      'description': 'Baddel matches your item with a suitable partner. Once they collect the item and confirm receipt, your final points are added to your wallet and can be redeemed for rewards.',
    },
  ];

  void goToLogin() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  void nextStep() {
    if (currentStep < steps.length - 1) {
      setState(() {
        currentStep++;
      });
    } else {
      goToLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = steps[currentStep];

    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFC),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ScrollableFlow(
              intrinsic: false,
              padding: const EdgeInsets.fromLTRB(24, 25, 24, 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: goToLogin,
                      child: const Text(
                        'Skip',
                        style: TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 144,
                          height: 144,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF7DC9A3), Color(0xFF5CAD7D)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x332D7A4E),
                                blurRadius: 24,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Icon(
                            step['icon'],
                            size: 64,
                            color: Colors.white,
                          ),
                        ),

                        const SizedBox(height: 40),

                        Text(
                          step['title'],
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF1A1D1F),
                            fontSize: 32,
                            fontWeight: FontWeight.w600,
                            height: 1.15,
                          ),
                        ),

                        const SizedBox(height: 20),

                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 390),
                          child: Text(
                            step['description'],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF6B7280),
                              fontSize: 16,
                              height: 1.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: List.generate(steps.length, (index) {
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                width: index == currentStep ? 40 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: index == currentStep
                                      ? const Color(0xFF7DC9A3)
                                      : const Color(0xFFD1D5DB),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              );
                            }),
                          ),

                          const SizedBox(height: 32),

                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: nextStep,
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 60),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 16,
                                ),
                                backgroundColor: const Color(0xFF7DC9A3),
                                foregroundColor: Colors.white,
                                elevation: 3,
                                shadowColor: const Color(0x402D7A4E),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      currentStep < steps.length - 1
                                          ? 'Next'
                                          : 'Get Started',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(width: 10),

                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 24,
                                  ),
                                ],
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
      ),
    );
  }
}
