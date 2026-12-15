import '../core/widgets/backend_points.dart';
import '../core/widgets/backend_user_name.dart';
import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';
import '../core/layout/responsive_layout.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'address_editor.dart';
import 'home_screen.dart';
import 'rewards_screen.dart';
import 'login_screen.dart';
import 'notifications_screen.dart';
import 'help_support_screen.dart';
import 'about_baddel_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Stream<Map<String, dynamic>> profileUpdates(String uid) async* {
    while (FirebaseAuth.instance.currentUser?.uid == uid) {
      final response = await ApiService.get('/users/me');

      if (FirebaseAuth.instance.currentUser?.uid != uid) return;

      yield Map<String, dynamic>.from(response as Map);

      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color lightBackground = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  void goHome(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  void goRewards(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const RewardsScreen()),
    );
  }

  void openNotifications(BuildContext context) {
    NotificationsScreen.show(context);
  }

  void openHelpSupport(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
    );
  }

  void openAboutBaddel(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AboutBaddelScreen()),
    );
  }

  Future<void> logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  void showMyAddress(BuildContext context, String uid) {
    AddressEditor.show(context, uid);
  }

  Future<void> showPersonalInformation(
    BuildContext context, {
    required User user,
    required Map<String, dynamic> data,
  }) async {
    late final Map<String, dynamic> account;

    try {
      final response = await ApiService.get('/users/me');

      if (response is! Map ||
          response['role'] != 'user' ||
          response['is_active'] != true) {
        throw const ApiException('Invalid user account.');
      }

      account = Map<String, dynamic>.from(response);
    } catch (error) {
      if (context.mounted) {
        _showPortalToast(
          context,
          SnackBar(content: Text('Could not load profile: $error')),
        );
      }
      return;
    }

    if (!context.mounted) return;

    final nameController = TextEditingController(
      text: (account['full_name'] ?? '').toString(),
    );

    final emailController = TextEditingController(text: user.email ?? '');

    final phoneController = TextEditingController(
      text: (account['phone'] ?? '').toString(),
    );

    final dobController = TextEditingController(
      text: (account['date_of_birth'] ?? '').toString(),
    );

    String? gender = (account['gender'] ?? '').toString();

    if (gender.isEmpty ||
        !['Female', 'Male', 'Prefer not to say'].contains(gender)) {
      gender = null;
    }

    DateTime? selectedDate = DateTime.tryParse(dobController.text);
    bool saving = false;

    final formKey = GlobalKey<FormState>();

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              Future<void> selectDate() async {
                final now = DateTime.now();

                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: selectedDate ?? DateTime(2000),
                  firstDate: DateTime(1900),
                  lastDate: now,
                  helpText: 'Select Date of Birth',
                );

                if (picked != null) {
                  setDialogState(() {
                    selectedDate = picked;

                    dobController.text =
                        '${picked.year.toString().padLeft(4, '0')}-'
                        '${picked.month.toString().padLeft(2, '0')}-'
                        '${picked.day.toString().padLeft(2, '0')}';
                  });
                }
              }

              Future<void> saveInformation() async {
                if (!(formKey.currentState?.validate() ?? false)) {
                  return;
                }

                setDialogState(() => saving = true);

                final newName = nameController.text.trim();
                final newEmail = emailController.text.trim();
                final oldEmail = user.email ?? '';

                final emailChanged =
                    newEmail.toLowerCase() != oldEmail.toLowerCase();

                try {
                  final phone = phoneController.text.trim();
                  final dob = dobController.text.trim();

                  await ApiService.patch('/users/me', {
                    'full_name': newName,
                    'phone': phone.isEmpty ? null : phone,
                    'date_of_birth': dob.isEmpty ? null : dob,
                    'gender': gender,
                  });

                  if (user.displayName != newName) {
                    try {
                      await user.updateDisplayName(newName);
                    } on FirebaseAuthException {
                      // PostgreSQL remains the profile name source.
                    }
                  }

                  String message = 'Personal information updated successfully!';

                  if (emailChanged) {
                    try {
                      await user.verifyBeforeUpdateEmail(newEmail);

                      message =
                          'Profile saved! A verification link was sent '
                          'to $newEmail. Verify it to update your email.';
                    } on FirebaseAuthException catch (error) {
                      if (error.code == 'requires-recent-login') {
                        message =
                            'Profile saved. To change your email, '
                            'log out, sign in again, and retry.';
                      } else {
                        message =
                            'Profile saved, but email verification failed: '
                            '${error.message ?? error.code}';
                      }
                    }
                  }

                  if (!dialogContext.mounted) return;

                  Navigator.pop(dialogContext);

                  if (context.mounted) {
                    _showPortalToast(
                      context,
                      SnackBar(
                        content: Text(message),
                        backgroundColor: darkGreen,
                        duration: const Duration(seconds: 6),
                      ),
                    );
                  }
                } catch (error) {
                  if (!dialogContext.mounted) return;

                  setDialogState(() => saving = false);

                  _showPortalToast(
                    dialogContext,
                    SnackBar(content: Text('Could not save: $error')),
                  );
                }
              }

              return AlertDialog(
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                title: const Row(
                  children: [
                    Icon(Icons.person_outline_rounded, color: darkGreen),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Personal Information',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: darkText,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 420,
                  child: SingleChildScrollView(
                    child: Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Manage your personal details below.',
                            style: TextStyle(color: grayText, fontSize: 13),
                          ),
                          const SizedBox(height: 22),

                          _profileField(
                            controller: nameController,
                            label: 'Full Name',
                            icon: Icons.person_outline_rounded,
                            requiredField: true,
                            maxLength: 100,
                          ),

                          const SizedBox(height: 16),

                          _profileField(
                            controller: emailController,
                            label: 'Email Address',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            requiredField: true,
                            validator: (value) {
                              final email = (value ?? '').trim();

                              if (email.isEmpty) {
                                return 'Please enter your email';
                              }

                              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                  .hasMatch(email)) {
                                return 'Please enter a valid email';
                              }

                              return null;
                            },
                          ),

                          const SizedBox(height: 7),

                          const Text(
                            'Changing your email requires verification.',
                            style: TextStyle(color: grayText, fontSize: 11),
                          ),

                          const SizedBox(height: 16),

                          _profileField(
                            controller: phoneController,
                            label: 'Phone Number',
                            icon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            maxLength: 20,
                            validator: (value) {
                              final phone = (value ?? '').trim();

                              if (phone.isEmpty) return null;

                              if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(
                                phone.replaceAll(RegExp(r'[\s()-]'), ''),
                              )) {
                                return 'Enter a valid phone number';
                              }

                              return null;
                            },
                          ),

                          const SizedBox(height: 16),

                          TextFormField(
                            controller: dobController,
                            readOnly: true,
                            onTap: saving ? null : selectDate,
                            decoration:
                                _inputDecoration(
                                  label: 'Date of Birth',
                                  icon: Icons.calendar_month_outlined,
                                ).copyWith(
                                  suffixIcon: IconButton(
                                    tooltip: 'Choose date',
                                    onPressed: saving ? null : selectDate,
                                    icon: const Icon(
                                      Icons.calendar_today_outlined,
                                      color: darkGreen,
                                      size: 19,
                                    ),
                                  ),
                                ),
                          ),

                          const SizedBox(height: 16),

                          DropdownButtonFormField<String>(
                            initialValue: gender,
                            decoration: _inputDecoration(
                              label: 'Gender',
                              icon: Icons.people_outline_rounded,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Female',
                                child: Text('Female'),
                              ),
                              DropdownMenuItem(
                                value: 'Male',
                                child: Text('Male'),
                              ),
                              DropdownMenuItem(
                                value: 'Prefer not to say',
                                child: Text('Prefer not to say'),
                              ),
                            ],
                            onChanged: saving
                                ? null
                                : (value) {
                                    setDialogState(() {
                                      gender = value;
                                    });
                                  },
                          ),

                          const SizedBox(height: 24),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: saving ? null : saveInformation,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: darkGreen,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              child: saving
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Save Changes',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: grayText),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      nameController.dispose();
      emailController.dispose();
      phoneController.dispose();
      dobController.dispose();
    }
  }

  static InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: darkGreen, size: 21),
      filled: true,
      fillColor: lightBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: green, width: 2),
      ),
    );
  }

  static Widget _profileField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool requiredField = false,
    TextInputType? keyboardType,
    int? maxLength,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      decoration: _inputDecoration(
        label: label,
        icon: icon,
      ).copyWith(counterText: ''),
      validator:
          validator ??
          (value) {
            if (requiredField && (value == null || value.trim().isEmpty)) {
              return 'Please enter $label';
            }
            return null;
          },
    );
  }

  String formatNumber(int number) {
    return number.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: lightBackground,
        body: Center(
          child: ElevatedButton(
            onPressed: () => logout(context),
            child: const Text('Please sign in'),
          ),
        ),
      );
    }

    return StreamBuilder<Map<String, dynamic>>(
      stream: profileUpdates(user.uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: lightBackground,
            body: Center(
              child: Text('Unable to load profile: ${snapshot.error}'),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Scaffold(
            backgroundColor: lightBackground,
            body: Center(child: CircularProgressIndicator(color: green)),
          );
        }

        final data = snapshot.data!;

        if (data['role'] != 'user' || data['is_active'] != true) {
          return Scaffold(
            backgroundColor: lightBackground,
            body: Center(
              child: ElevatedButton(
                onPressed: () => logout(context),
                child: const Text('Back to Login'),
              ),
            ),
          );
        }

        final storedName = (data['full_name'] as String?)?.trim() ?? '';

        final name = storedName.isNotEmpty ? storedName : 'User';

        final email = user.email ?? '';

        return Scaffold(
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Row(
                    children: [
                      _navItem(
                        icon: Icons.home_rounded,
                        text: 'Home',
                        onTap: () => goHome(context),
                      ),
                      _navItem(
                        icon: Icons.card_giftcard_rounded,
                        text: 'Rewards',
                        onTap: () => goRewards(context),
                      ),
                      _navItem(
                        icon: Icons.person_outline_rounded,
                        text: 'Profile',
                        selected: true,
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          backgroundColor: lightBackground,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 26, 22, 110),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ResponsiveSections(
                              leftSections: const [0],
                              sections: [
                                [
                                  const Text(
                                    'Profile',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 28),

                                  Center(
                                    child: Container(
                                      width: 96,
                                      height: 96,
                                      decoration: BoxDecoration(
                                        color: green.withValues(alpha: 0.20),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.person_rounded,
                                        color: darkGreen,
                                        size: 52,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 16),

                                  Center(
                                    child: BackendUserName(
                                      key: ValueKey(name),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: darkText,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 5),

                                  Center(
                                    child: Text(
                                      email,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: grayText,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 28),

                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(22),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF78C9A3),
                                          Color(0xFF5CAF82),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(24),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x242F6B52),
                                          blurRadius: 18,
                                          offset: Offset(0, 7),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        const Wrap(
                                          alignment: WrapAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.eco_outlined,
                                              color: Colors.white,
                                              size: 25,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Your Impact',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),

                                        const SizedBox(height: 24),

                                        Row(
                                          children: [
                                            Expanded(
                                              child: BackendPoints(
                                                builder: (points) =>
                                                    _impactItem(
                                                      number: points,
                                                      label: 'Points',
                                                    ),
                                              ),
                                            ),
                                            Container(
                                              width: 1,
                                              height: 50,
                                              color: Colors.white.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                            const Expanded(
                                              child: _ImpactCount(
                                                number: '0',
                                                label: 'Items',
                                              ),
                                            ),
                                            Container(
                                              width: 1,
                                              height: 50,
                                              color: Colors.white.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                            const Expanded(
                                              child: _ImpactCount(
                                                number: '0',
                                                label: 'Collected',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 30),
                                ],
                                [
                                  const Text(
                                    'Account',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Column(
                                      children: [
                                        _menuItem(
                                          icon: Icons.person_outline_rounded,
                                          title: 'Personal Information',
                                          onTap: () {
                                            showPersonalInformation(
                                              context,
                                              user: user,
                                              data: data,
                                            );
                                          },
                                        ),

                                        _divider(),

                                        _menuItem(
                                          icon: Icons.location_on_outlined,
                                          title: 'My Address',
                                          onTap: () {
                                            showMyAddress(context, user.uid);
                                          },
                                        ),

                                        _divider(),

                                        _menuItem(
                                          icon:
                                              Icons.notifications_none_rounded,
                                          title: 'Notifications',
                                          onTap: () =>
                                              openNotifications(context),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 28),

                                  const Text(
                                    'Support',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: borderColor),
                                    ),
                                    child: Column(
                                      children: [
                                        _menuItem(
                                          icon: Icons.help_outline_rounded,
                                          title: 'Help & Support',
                                          onTap: () => openHelpSupport(context),
                                        ),

                                        _divider(),

                                        _menuItem(
                                          icon: Icons.info_outline_rounded,
                                          title: 'About Baddel',
                                          onTap: () => openAboutBaddel(context),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 28),

                                  SizedBox(
                                    width: double.infinity,
                                    height: 58,
                                    child: OutlinedButton(
                                      onPressed: () => logout(context),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFFDC5A5A,
                                        ),
                                        backgroundColor: Colors.white,
                                        side: const BorderSide(
                                          color: Color(0xFFF1CACA),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                      ),
                                      child: const Wrap(
                                        alignment: WrapAlignment.center,
                                        children: [
                                          Icon(Icons.logout_rounded, size: 21),
                                          SizedBox(width: 9),
                                          Text(
                                            'Log Out',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 16),

                                  const Center(
                                    child: Text(
                                      'Baddel • Version 1.0',
                                      style: TextStyle(
                                        color: Color(0xFF9CA3AF),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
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
      },
    );
  }

  static Widget _impactItem({required String number, required String label}) {
    return Column(
      children: [
        Text(
          number,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(color: Color(0xFFEAF8F1), fontSize: 12),
        ),
      ],
    );
  }

  static Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 18),
      child: Divider(height: 1, color: borderColor),
    );
  }

  static Widget _menuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFEDF8F2),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: darkGreen, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: darkText,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF9CA3AF)),
          ],
        ),
      ),
    );
  }

  static Widget _navItem({
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? green : const Color(0xFF9CA3AF),
                size: 25,
              ),
              const SizedBox(height: 4),
              Text(
                text,
                style: TextStyle(
                  color: selected ? darkGreen : const Color(0xFF9CA3AF),
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImpactCount extends StatelessWidget {
  final String number;
  final String label;

  const _ImpactCount({required this.number, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          number,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(color: Color(0xFFEAF8F1), fontSize: 12),
        ),
      ],
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
