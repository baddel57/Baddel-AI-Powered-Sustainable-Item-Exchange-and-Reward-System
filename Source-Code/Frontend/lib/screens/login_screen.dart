import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'signup_screen.dart';
import 'home_screen.dart';
import 'partner_access_screen.dart';
import 'admin_access_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  bool hidePassword = true;
  bool isLoading = false;

  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF5CAD7D);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    _showPortalToast(
      context,
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void goToSignup() {
    if (isLoading) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SignupScreen()),
    );
  }

  void goToPartnerAccess() {
    if (isLoading) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PartnerAccessScreen()),
    );
  }

  void goToAdminAccess() {
    if (isLoading) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminAccessScreen()),
    );
  }

  Future<void> signIn() async {
    if (isLoading) return;

    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage('Please enter your email and password.');
      return;
    }

    setState(() => isLoading = true);

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;

      if (user == null) {
        showMessage('Unable to sign in. Please try again.');
        return;
      }

      try {
        final account = await ApiService.get('/users/me');

        if (account is! Map ||
            account['role'] != 'user' ||
            account['is_active'] != true) {
          await FirebaseAuth.instance.signOut();
          showMessage('This account cannot access the user portal.');
          return;
        }
      } catch (error) {
        await FirebaseAuth.instance.signOut();
        showMessage('Account verification failed: $error');
        return;
      }
      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      String message;

      switch (e.code) {
        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;
        case 'user-disabled':
          message = 'This account has been disabled.';
          break;
        case 'network-request-failed':
          message = 'Network error. Check your connection.';
          break;
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          message = 'Incorrect email or password.';
          break;
        case 'too-many-requests':
          message = 'Too many attempts. Please try again later.';
          break;
        default:
          message = e.message ?? 'Unable to sign in.';
      }

      showMessage(message);
    } catch (_) {
      showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // =====================================
  // FORGOT PASSWORD
  // =====================================

  Future<void> resetPassword() async {
    if (isLoading) return;

    final resetController = TextEditingController(
      text: emailController.text.trim(),
    );

    bool sending = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              Future<void> sendResetEmail() async {
                if (sending) return;

                final email = resetController.text.trim();

                if (email.isEmpty) {
                  _showPortalToast(
                    context,
                    const SnackBar(
                      content: Text('Please enter your email address.'),
                    ),
                  );
                  return;
                }

                final validEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                    .hasMatch(email);

                if (!validEmail) {
                  _showPortalToast(
                    context,
                    const SnackBar(
                      content: Text('Please enter a valid email address.'),
                    ),
                  );
                  return;
                }

                setDialogState(() => sending = true);

                try {
                  await FirebaseAuth.instance.sendPasswordResetEmail(
                    email: email,
                  );

                  if (!dialogContext.mounted) return;

                  Navigator.pop(dialogContext);

                  if (!mounted) return;

                  await showDialog<void>(
                    context: context,
                    builder: (successContext) {
                      return AlertDialog(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        title: const Row(
                          children: [
                            Icon(Icons.mark_email_read_outlined, color: green),
                            SizedBox(width: 10),
                            Expanded(child: Text('Check Your Email')),
                          ],
                        ),
                        content: Text(
                          'If an account exists for $email, '
                          'a password reset link will be sent.\n\n'
                          'Check your inbox and spam folder. '
                          'Open the link to create a new password.',
                        ),
                        actions: [
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(successContext);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Got It'),
                          ),
                        ],
                      );
                    },
                  );
                } on FirebaseAuthException catch (e) {
                  if (!mounted) return;

                  String message;

                  switch (e.code) {
                    case 'invalid-email':
                      message = 'Invalid email address.';
                      break;
                    case 'too-many-requests':
                      message = 'Too many requests. Please try again later.';
                      break;
                    case 'network-request-failed':
                      message = 'Network error. Check your connection.';
                      break;
                    case 'user-not-found':
                      message =
                          'If an account exists for this email, '
                          'a reset link will be sent.';
                      break;
                    default:
                      message = e.message ?? 'Unable to send reset email.';
                  }

                  showMessage(message);
                } catch (_) {
                  showMessage('Something went wrong. Please try again.');
                } finally {
                  if (dialogContext.mounted) {
                    setDialogState(() => sending = false);
                  }
                }
              }

              return AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: const Text(
                  'Reset Your Password',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: darkText,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Enter your registered email address. '
                      'We will send you a link to reset your password.',
                      style: TextStyle(color: grayText, height: 1.5),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: resetController,
                      enabled: !sending,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        hintText: 'Enter your email',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: green, width: 2),
                        ),
                      ),
                      onSubmitted: (_) {
                        sendResetEmail();
                      },
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: sending
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: grayText),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: sending ? null : sendResetEmail,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                    ),
                    child: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Send Reset Link'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      resetController.dispose();
    }
  }

  // =====================================
  // INPUT DESIGN
  // =====================================

  InputDecoration inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
      prefixIcon: Icon(icon, color: const Color(0xFF9CA3AF)),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: green, width: 2),
      ),
    );
  }

  Widget _providerButton(String label, Widget mark) => OutlinedButton(
    key: ValueKey('provider-${label.toLowerCase()}'),
    onPressed: null,
    style: OutlinedButton.styleFrom(
      foregroundColor: darkText,
      backgroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      side: const BorderSide(color: borderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    child: Row(
      key: ValueKey('provider-content-${label.toLowerCase()}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [mark, const SizedBox(width: 10), Text(label)],
    ),
  );

  // =====================================
  // LOGIN SCREEN DESIGN
  // =====================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFBFC),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 50),

                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [green, darkGreen],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x332D7A4E),
                            blurRadius: 18,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.recycling_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                  ),

                  const SizedBox(height: 35),

                  const Center(
                    child: Text(
                      'Welcome Back',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: darkText,
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  const Center(
                    child: Text(
                      'Sign in to continue your Baddel journey',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: grayText, fontSize: 16),
                    ),
                  ),

                  const SizedBox(height: 42),

                  const Text(
                    'Email',
                    style: TextStyle(
                      color: darkText,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 8),

                  TextField(
                    controller: emailController,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.emailAddress,
                    enabled: !isLoading,
                    decoration: inputDecoration(
                      hint: 'Enter your email',
                      icon: Icons.email_outlined,
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    'Password',
                    style: TextStyle(
                      color: darkText,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 8),

                  TextField(
                    controller: passwordController,
                    onSubmitted: (_) => signIn(),
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.done,
                    obscureText: hidePassword,
                    enabled: !isLoading,
                    decoration: inputDecoration(
                      hint: 'Enter your password',
                      icon: Icons.lock_outline_rounded,
                      suffix: IconButton(
                        onPressed: () {
                          setState(() {
                            hidePassword = !hidePassword;
                          });
                        },
                        icon: Icon(
                          hidePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: const Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 6),

                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: isLoading ? null : resetPassword,
                      child: const Text(
                        'Forgot Password?',
                        style: TextStyle(
                          color: green,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : signIn,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        elevation: 2,
                        shadowColor: const Color(0x402D7A4E),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : const Text(
                              'Sign In',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 30),

                  const Row(
                    children: [
                      Expanded(child: Divider(color: borderColor)),
                      Expanded(
                        flex: 3,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            'or continue with',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: borderColor)),
                    ],
                  ),

                  const SizedBox(height: 26),

                  LayoutBuilder(
                    builder: (context, bounds) {
                      final scaler = MediaQuery.textScalerOf(context);
                      final minimumWidth = scaler.scale(14) > 18
                          ? 220.0
                          : 160.0;
                      final paired = bounds.maxWidth >= minimumWidth * 2 + 14;
                      final width = paired
                          ? (bounds.maxWidth - 14) / 2
                          : bounds.maxWidth;
                      final height = (scaler.scale(22) + 24).clamp(
                        56.0,
                        double.infinity,
                      );
                      return Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          SizedBox(
                            width: width,
                            height: height,
                            child: _providerButton(
                              'Google',
                              const Text(
                                'G',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            height: height,
                            child: _providerButton(
                              'Apple',
                              const Icon(Icons.apple, size: 24),
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 26),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          "Don't have an account?",
                          style: TextStyle(color: grayText, fontSize: 15),
                        ),
                        TextButton(
                          onPressed: isLoading ? null : goToSignup,
                          child: const Text(
                            'Sign Up',
                            style: TextStyle(
                              color: green,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                          onPressed: isLoading ? null : goToPartnerAccess,
                          child: const Text(
                            'Partner Access',
                            style: TextStyle(color: grayText, fontSize: 13),
                          ),
                        ),

                        const Text(
                          '•',
                          style: TextStyle(color: Color(0xFFD1D5DB)),
                        ),

                        TextButton(
                          onPressed: isLoading ? null : goToAdminAccess,
                          child: const Text(
                            'Admin Access',
                            style: TextStyle(color: grayText, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
