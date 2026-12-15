import 'package:flutter/material.dart';

class AboutBaddelScreen extends StatelessWidget {
  const AboutBaddelScreen({super.key});

  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  Widget infoCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF8F1),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: darkGreen, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: darkText,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    color: grayText,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        surfaceTintColor: background,
        elevation: 0,
        title: const Text(
          'About Baddel',
          style: TextStyle(color: darkText, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: darkText),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF79C9A3), Color(0xFF5CAF82)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.eco_rounded, size: 58, color: Colors.white),
                      SizedBox(height: 14),
                      Text(
                        'Baddel',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Give your furniture a second life.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                const Text(
                  'Our Mission',
                  style: TextStyle(
                    color: darkText,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Baddel aims to reduce furniture waste by '
                  'connecting people who have unwanted furniture '
                  'with collection and reuse partners. '
                  'Our goal is to make sustainable choices '
                  'easier and more rewarding.',
                  style: TextStyle(color: grayText, fontSize: 14, height: 1.6),
                ),
                const SizedBox(height: 28),
                const Text(
                  'How Baddel Works',
                  style: TextStyle(
                    color: darkText,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                infoCard(
                  icon: Icons.camera_alt_outlined,
                  title: '1. Submit Your Furniture',
                  description:
                      'Take photos of your unwanted furniture '
                      'and submit a collection request.',
                ),
                infoCard(
                  icon: Icons.psychology_outlined,
                  title: '2. Smart Evaluation',
                  description:
                      'Baddel is being developed to use AI '
                      'to help identify and evaluate furniture.',
                ),
                infoCard(
                  icon: Icons.local_shipping_outlined,
                  title: '3. Partner Collection',
                  description:
                      'Collection partners will review requests '
                      'and coordinate pickup when available.',
                ),
                infoCard(
                  icon: Icons.card_giftcard_outlined,
                  title: '4. Earn Rewards',
                  description:
                      'Verified contributions will be eligible '
                      'for points and rewards once the '
                      'collection is confirmed.',
                ),
                const SizedBox(height: 25),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF8F1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.public_rounded, color: darkGreen, size: 34),
                      SizedBox(height: 10),
                      Text(
                        'Supporting a Sustainable Future',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: darkText,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Baddel supports the sustainability '
                        'and circular economy goals of '
                        'Saudi Vision 2030.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: grayText,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                const Center(
                  child: Text(
                    'Baddel • Version 1.0',
                    style: TextStyle(color: grayText, fontSize: 12),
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
