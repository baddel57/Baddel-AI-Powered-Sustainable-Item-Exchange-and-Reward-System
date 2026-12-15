import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_options.dart';
import 'core/services/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: ApiConnectionTest(),
    ),
  );
}

class ApiConnectionTest extends StatefulWidget {
  const ApiConnectionTest({super.key});

  @override
  State<ApiConnectionTest> createState() => _ApiConnectionTestState();
}

class _ApiConnectionTestState extends State<ApiConnectionTest> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  String result = '';

  Future<void> testAuthentication() async {
    setState(() {
      loading = true;
      result = 'Testing authentication...';
    });

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      final response = await ApiService.testAuthentication();

      if (!mounted) return;

      setState(() {
        result =
            'Firebase login: Successful\n'
            'Backend authentication: Successful\n\n'
            '${response['message']}';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        result = 'Test failed:\n$error';
      });
    } finally {
      passwordController.clear();

      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Baddel Authentication Test')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: loading ? null : testAuthentication,
                  child: const Text('Test Authentication'),
                ),
                const SizedBox(height: 24),
                if (loading) const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  result,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
