import '../core/layout/responsive_layout.dart';

import 'dart:async';

import 'package:flutter/material.dart';

class AiProcessingScreen extends StatefulWidget {
  const AiProcessingScreen({super.key, required this.analysisCompleted});

  final ValueNotifier<bool> analysisCompleted;

  @override
  State<AiProcessingScreen> createState() => _AiProcessingScreenState();
}

class _AiProcessingScreenState extends State<AiProcessingScreen> {
  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFFAFBFC);

  int currentStep = 0;
  Timer? timer;
  bool finishing = false;

  final List<String> steps = [
    'Identifying item type',
    'Checking visible condition',
    'Estimating item quality',
  ];

  @override
  void initState() {
    super.initState();
    widget.analysisCompleted.addListener(onAnalysisCompleted);

    if (widget.analysisCompleted.value) {
      onAnalysisCompleted();
    }
  }

  void onAnalysisCompleted() {
    if (!mounted || !widget.analysisCompleted.value || finishing) {
      return;
    }

    finishing = true;

    timer = Timer.periodic(const Duration(milliseconds: 600), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (currentStep < steps.length) {
        setState(() {
          currentStep++;
        });
      }

      if (currentStep == steps.length) {
        timer.cancel();
      }
    });
  }

  bool isStepComplete(int index) => index < currentStep;
  @override
  void dispose() {
    widget.analysisCompleted.removeListener(onAnalysisCompleted);
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ScrollableFlow(
              child: Column(
                children: [
                  const Spacer(),

                  Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDF8F2),
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F2F6B52),
                          blurRadius: 30,
                          offset: Offset(0, 10),
                        ),
                      ],
                      border: Border.all(color: const Color(0xFFD9EEE3)),
                    ),
                    child: Center(
                      child: currentStep == steps.length
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: darkGreen,
                              size: 65,
                            )
                          : const SizedBox(
                              width: 58,
                              height: 58,
                              child: CircularProgressIndicator(
                                color: green,
                                strokeWidth: 5,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 40),

                  Text(
                    currentStep == steps.length
                        ? 'Analysis Complete'
                        : 'Analyzing Your Item',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: darkText,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 14),

                  const Text(
                    'Baddel AI is reviewing your photos to understand the item and its visible condition.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: grayText,
                      fontSize: 15,
                      height: 1.6,
                    ),
                  ),

                  const SizedBox(height: 42),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Column(
                      children: List.generate(steps.length, (index) {
                        final bool complete = isStepComplete(index);

                        final bool active = index == currentStep;

                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: index == steps.length - 1 ? 0 : 22,
                          ),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: complete || active
                                      ? const Color(0xFFDEF2E8)
                                      : const Color(0xFFF3F4F6),
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: complete
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: darkGreen,
                                          size: 21,
                                        )
                                      : active
                                      ? const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: darkGreen,
                                          ),
                                        )
                                      : Text(
                                          '${index + 1}',
                                          style: const TextStyle(
                                            color: Color(0xFF9CA3AF),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                ),
                              ),

                              const SizedBox(width: 14),

                              Expanded(
                                child: Text(
                                  steps[index],
                                  style: TextStyle(
                                    color: complete || active
                                        ? darkText
                                        : const Color(0xFF9CA3AF),
                                    fontSize: 15,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),

                              if (complete)
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: green,
                                  size: 21,
                                ),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),

                  const SizedBox(height: 28),

                  const Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        color: darkGreen,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'This may take a few moments',
                        style: TextStyle(color: grayText, fontSize: 13),
                      ),
                    ],
                  ),

                  const Spacer(),

                  const Text(
                    'Please keep this screen open while your item is being analyzed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFF9CA3AF),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
