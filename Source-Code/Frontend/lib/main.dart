import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'screens/onboarding_screen.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const BaddelApp());
}

class BaddelApp extends StatelessWidget {
  const BaddelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Baddel',
      theme: AppTheme.light,
      scrollBehavior: const BaddelScrollBehavior(),
      home: const OnboardingScreen(),
    );
  }
}
