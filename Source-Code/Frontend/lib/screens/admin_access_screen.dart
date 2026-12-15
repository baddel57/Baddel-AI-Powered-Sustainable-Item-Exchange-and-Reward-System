import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'admin_dashboard_screen.dart';

class AdminAccessScreen extends StatefulWidget {
  const AdminAccessScreen({super.key});

  @override
  State<AdminAccessScreen> createState() => _AdminAccessScreenState();
}

class _AdminAccessScreenState extends State<AdminAccessScreen> {
  static const Color adminColor = Color(0xFF374151);
  static const Color adminDark = Color(0xFF1F2937);
  static const Color background = Color(0xFFF8FAFC);
  static const Color grayText = Color(0xFF6B7280);
  static const Color border = Color(0xFFE5E7EB);

  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool hidePassword = true;
  bool isLoading = false;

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

  // =====================================
  // SECURE ADMIN LOGIN
  // =====================================

  Future<void> login() async {
    if (isLoading) return;

    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage('Enter your admin email and password.');
      return;
    }

    setState(() => isLoading = true);

    try {
      final auth = FirebaseAuth.instance;

      // Avoid retaining an unrelated user's session.
      if (auth.currentUser != null) {
        await auth.signOut();
      }

      final credential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = credential.user;

      if (user == null) {
        showMessage('Unable to sign in.');
        return;
      }

      // Force a fresh token to check current admin permissions.
      final token = await user.getIdTokenResult(true);

      final isAdmin = token.claims?['admin'] == true;

      if (!isAdmin) {
        await auth.signOut();
        showMessage(
          'Access denied. This account does not have '
          'administrator permissions.',
        );
        return;
      }

      // Verify administrator access through the PostgreSQL backend.
      try {
        await ApiService.get('/admin-dashboard/statistics');
      } catch (_) {
        await auth.signOut();
        showMessage('Unable to verify administrator access with the server.');
        return;
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
      );
    } on FirebaseAuthException catch (e) {
      String message;

      switch (e.code) {
        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          message = 'Incorrect email or password.';
          break;
        case 'user-disabled':
          message = 'This account has been disabled.';
          break;
        case 'too-many-requests':
          message = 'Too many attempts. Try again later.';
          break;
        case 'network-request-failed':
          message = 'Network error. Check your connection.';
          break;
        default:
          message = e.message ?? 'Admin login failed.';
      }

      showMessage(message);
    } catch (_) {
      showMessage('Unable to verify admin access. Please try again.');
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // =====================================
  // ADMIN PASSWORD RESET
  // =====================================

  Future<void> forgotPassword() async {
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
              Future<void> sendReset() async {
                if (sending) return;

                final email = resetController.text.trim();

                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  showMessage('Enter a valid email address.');
                  return;
                }

                setDialogState(() => sending = true);

                try {
                  await FirebaseAuth.instance.sendPasswordResetEmail(
                    email: email,
                  );

                  if (!dialogContext.mounted) return;

                  Navigator.pop(dialogContext);

                  showMessage(
                    'If an account exists for this email, '
                    'a password reset link will be sent. '
                    'Check your inbox and spam folder.',
                  );
                } on FirebaseAuthException catch (e) {
                  if (e.code == 'too-many-requests') {
                    showMessage('Too many requests. Try again later.');
                  } else if (e.code == 'network-request-failed') {
                    showMessage('Network error. Check your connection.');
                  } else if (e.code == 'user-not-found') {
                    showMessage(
                      'If an account exists for this email, '
                      'a reset link will be sent.',
                    );
                  } else {
                    showMessage(e.message ?? 'Could not send reset email.');
                  }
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
                title: const Text('Reset Admin Password'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Enter your admin account email. '
                      'Firebase will send a password reset link.',
                      style: TextStyle(color: grayText),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: resetController,
                      enabled: !sending,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onSubmitted: (_) => sendReset(),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: sending
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: sending ? null : sendReset,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: adminDark,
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
  // INPUT FIELD
  // =====================================

  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      enabled: !isLoading,
      obscureText: obscureText,
      keyboardType: obscureText
          ? TextInputType.visiblePassword
          : TextInputType.emailAddress,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
        prefixIcon: Icon(icon, color: grayText),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFFF9FAFB),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 18,
          horizontal: 16,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: adminColor, width: 1.5),
        ),
      ),
    );
  }

  // =====================================
  // ADMIN LOGIN DESIGN
  // =====================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: adminDark,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),

                  const SizedBox(height: 22),

                  const Text(
                    'Admin Portal',
                    style: TextStyle(
                      color: adminDark,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 7),

                  const Text(
                    'Baddel Administration',
                    style: TextStyle(color: grayText, fontSize: 15),
                  ),

                  const SizedBox(height: 36),

                  Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 15,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Welcome Back',
                          style: TextStyle(
                            color: adminDark,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 6),

                        const Text(
                          'Sign in to manage the Baddel platform.',
                          style: TextStyle(color: grayText, fontSize: 13),
                        ),

                        const SizedBox(height: 25),

                        _inputField(
                          controller: emailController,
                          hint: 'Admin email',
                          icon: Icons.email_outlined,
                        ),

                        const SizedBox(height: 16),

                        _inputField(
                          controller: passwordController,
                          hint: 'Password',
                          icon: Icons.lock_outline,
                          obscureText: hidePassword,
                          suffix: IconButton(
                            onPressed: isLoading
                                ? null
                                : () {
                                    setState(() {
                                      hidePassword = !hidePassword;
                                    });
                                  },
                            icon: Icon(
                              hidePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: grayText,
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: isLoading ? null : forgotPassword,
                            child: const Text(
                              'Forgot Password?',
                              style: TextStyle(
                                color: adminColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton.icon(
                            onPressed: isLoading ? null : login,
                            icon: isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.login_rounded),
                            label: Text(
                              isLoading ? 'Verifying...' : 'Log In',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: adminDark,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  TextButton.icon(
                    onPressed: isLoading ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Back to Baddel'),
                    style: TextButton.styleFrom(foregroundColor: grayText),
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

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'admin');
}
