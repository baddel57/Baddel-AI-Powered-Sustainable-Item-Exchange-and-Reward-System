import '../core/layout/app_toast.dart';

import '../core/services/api_service.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'partner_dashboard_screen.dart';

class PartnerAccessScreen extends StatefulWidget {
  const PartnerAccessScreen({super.key});

  @override
  State<PartnerAccessScreen> createState() => _PartnerAccessScreenState();
}

class _PartnerAccessScreenState extends State<PartnerAccessScreen> {
  static const Color blue = Color(0xFF0EA5E9);
  static const Color darkBlue = Color(0xFF0369A1);
  static const Color background = Color(0xFFF0F9FF);
  static const Color darkText = Color(0xFF111827);
  static const Color grayText = Color(0xFF6B7280);

  final FirebaseAuth auth = FirebaseAuth.instance;

  final loginEmail = TextEditingController();
  final loginPassword = TextEditingController();

  final businessName = TextEditingController();
  final contactName = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  final phone = TextEditingController();
  final businessAddress = TextEditingController();
  final weeklyCapacity = TextEditingController();
  final registrationNumber = TextEditingController();
  final supportingLink = TextEditingController();

  bool isLogin = true;
  bool loading = false;
  bool showLoginPassword = false;
  bool showRegisterPassword = false;
  bool showConfirmPassword = false;
  bool acceptedTerms = false;
  bool editingApplication = false;

  String? applicationStatus;
  String? reviewMessage;
  String? businessType;
  String? furniturePurpose;
  String? minimumCondition;
  String? transportation;
  String? storage;

  final Set<String> selectedCategories = {};
  final Set<String> selectedAreas = {};

  static const List<String> businessTypes = [
    'Furniture Reseller',
    'Furniture Refurbisher',
    'Furniture Recycler',
    'Donation Organization',
    'Other',
  ];

  static const List<String> furniturePurposes = [
    'Resell',
    'Repair or Refurbish',
    'Recycle',
    'Donate',
    'Multiple Purposes',
  ];

  static const List<String> categories = ['Chairs', 'Sofas', 'Tables', 'Other'];

  static const List<String> areas = [
    'North Jeddah',
    'South Jeddah',
    'East Jeddah',
    'West Jeddah',
    'Central Jeddah',
    'All Jeddah',
  ];

  @override
  void initState() {
    super.initState();
    _checkExistingPartnerSession();
  }

  @override
  void dispose() {
    for (final controller in [
      loginEmail,
      loginPassword,
      businessName,
      contactName,
      email,
      password,
      confirmPassword,
      phone,
      businessAddress,
      weeklyCapacity,
      registrationNumber,
      supportingLink,
    ]) {
      controller.dispose();
    }

    super.dispose();
  }

  Future<Map<String, dynamic>?> _application(String uid) async {
    if (auth.currentUser?.uid != uid) {
      throw const ApiException('Please log in again.');
    }

    final account = await ApiService.get('/users/me');

    if (account is! Map || account['is_active'] != true) {
      throw const ApiException('An active account is required.');
    }

    try {
      final response = await ApiService.get('/partners/me');

      if (response is! Map || response['partner'] is! Map) {
        throw const ApiException('Invalid partner response.');
      }

      final data = Map<String, dynamic>.from(response['partner'] as Map);

      if (auth.currentUser?.uid != uid) {
        throw const ApiException('Account session changed.');
      }

      return {
        'status': data['application_status'],
        'agreementApproved': data['agreement_approved'],
        'termsAccepted': data['terms_accepted'],
        'role': account['role'],
        'reviewMessage': data['review_message'],
        'businessName': data['company_name'],
        'contactName': data['contact_name'],
        'email': account['email'],
        'phone': account['phone'],
        'businessAddress': data['company_address'],
        'weeklyCapacity': data['weekly_capacity'],
        'registrationNumber': data['commercial_registration'],
        'supportingLink': data['supporting_link'],
        'businessType': data['business_type'],
        'furniturePurpose': data['furniture_purpose'],
        'minimumCondition': data['minimum_condition'],
        'transportation': data['transportation'],
        'storage': data['storage'],
        'serviceArea': data['service_area'],
      };
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  bool _isApproved(Map<String, dynamic> data) {
    return data['status'] == 'approved' &&
        data['agreementApproved'] == true &&
        data['termsAccepted'] == true &&
        data['role'] == 'partner';
  }

  void _openDashboard() {
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const PartnerDashboardScreen()),
    );
  }

  Future<void> _checkExistingPartnerSession() async {
    try {
      await auth.signOut();
    } catch (_) {
      _showMessage('Could not clear the previous session.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    _showPortalToast(context, SnackBar(content: Text(message)));
  }

  String _errorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'email-already-in-use':
          return 'This email is already registered. Please log in.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'weak-password':
          return 'Please use a stronger password.';
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          return 'Incorrect email or password.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again later.';
        case 'network-request-failed':
          return 'Check your internet connection.';
        default:
          return error.message ?? 'Authentication failed.';
      }
    }

    if (error is ApiException) {
      return error.message;
    }

    return error.toString();
  }

  void _clearRegistration() {
    businessName.clear();
    contactName.clear();
    email.clear();
    password.clear();
    confirmPassword.clear();
    phone.clear();
    businessAddress.clear();
    weeklyCapacity.clear();
    registrationNumber.clear();
    supportingLink.clear();

    businessType = null;
    furniturePurpose = null;
    minimumCondition = null;
    transportation = null;
    storage = null;

    selectedCategories.clear();
    selectedAreas.clear();

    acceptedTerms = false;
    showRegisterPassword = false;
    showConfirmPassword = false;
  }

  void _clearLogin() {
    loginEmail.clear();
    loginPassword.clear();
    showLoginPassword = false;
  }

  void _backToBaddel() {
    if (loading) return;

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      _showMessage('Baddel is not available in the navigation history.');
    }
  }

  void _openRegistration() {
    if (loading) return;

    _clearRegistration();
    _clearLogin();

    setState(() {
      isLogin = false;
      editingApplication = false;
      applicationStatus = null;
      reviewMessage = null;
    });
  }

  void _openLogin() {
    if (loading) return;

    _clearRegistration();
    _clearLogin();

    setState(() {
      isLogin = true;
      editingApplication = false;
      applicationStatus = null;
      reviewMessage = null;
    });
  }

  void _toggleArea(String area) {
    setState(() {
      if (area == 'All Jeddah') {
        if (selectedAreas.contains('All Jeddah')) {
          selectedAreas.clear();
        } else {
          selectedAreas
            ..clear()
            ..add('All Jeddah');
        }
      } else {
        selectedAreas.remove('All Jeddah');

        if (!selectedAreas.add(area)) {
          selectedAreas.remove(area);
        }
      }
    });
  }

  String _areaValue() {
    if (selectedAreas.contains('All Jeddah')) {
      return 'All Jeddah';
    }

    final values = selectedAreas.toList()..sort();
    return values.join(', ');
  }

  void _restoreAreas(dynamic value) {
    selectedAreas.clear();

    final List<String> values;

    if (value is List) {
      values = value.map((e) => e.toString()).toList();
    } else {
      values = (value ?? '')
          .toString()
          .split(',')
          .map((e) => e.trim())
          .toList();
    }

    selectedAreas.addAll(values.where((area) => areas.contains(area)));

    if (selectedAreas.contains('All Jeddah')) {
      selectedAreas
        ..clear()
        ..add('All Jeddah');
    }
  }

  Future<void> _login() async {
    final enteredEmail = loginEmail.text.trim();
    final enteredPassword = loginPassword.text;

    if (enteredEmail.isEmpty || enteredPassword.isEmpty) {
      _showMessage('Please enter your email and password.');
      return;
    }

    setState(() => loading = true);

    try {
      final credential = await auth.signInWithEmailAndPassword(
        email: enteredEmail,
        password: enteredPassword,
      );

      final user = credential.user;

      if (user == null) {
        throw Exception('Unable to sign in.');
      }

      final snapshot = await _application(user.uid);

      if (snapshot == null) {
        await auth.signOut();
        _showMessage('No partner application is linked to this account.');
        return;
      }

      final data = snapshot;

      if (!mounted) return;

      loginPassword.clear();

      // APPROVED PARTNERS GO DIRECTLY TO THE DASHBOARD.
      if (_isApproved(data)) {
        _openDashboard();
        return;
      }

      final status = (data['status'] ?? 'pending').toString();

      setState(() {
        applicationStatus = status;
        reviewMessage = data['reviewMessage']?.toString();
        editingApplication = false;
      });

      if (status == 'rejected' || status == 'more_info') {
        _fillApplication(data);
      }
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  void _fillApplication(Map<String, dynamic> data) {
    _clearRegistration();

    businessName.text = (data['businessName'] ?? '').toString();
    contactName.text = (data['contactName'] ?? '').toString();
    email.text = (data['email'] ?? '').toString();
    phone.text = (data['phone'] ?? '').toString();
    businessAddress.text = (data['businessAddress'] ?? '').toString();
    weeklyCapacity.text = (data['weeklyCapacity'] ?? '').toString();
    registrationNumber.text = (data['registrationNumber'] ?? '').toString();
    supportingLink.text = (data['supportingLink'] ?? '').toString();

    setState(() {
      businessType = data['businessType']?.toString();
      furniturePurpose = data['furniturePurpose']?.toString();
      minimumCondition = data['minimumCondition']?.toString();
      transportation = data['transportation']?.toString();
      storage = data['storage']?.toString();

      acceptedTerms = data['termsAccepted'] == true;

      final savedCategories = data['categories'];

      if (savedCategories is List) {
        selectedCategories.addAll(
          savedCategories.map((value) => value.toString()),
        );
      }

      _restoreAreas(data['serviceArea']);
    });
  }

  bool _validate() {
    if ([
      businessName,
      contactName,
      email,
      phone,
      businessAddress,
      weeklyCapacity,
    ].any((controller) => controller.text.trim().isEmpty)) {
      _showMessage('Please complete all required business fields.');
      return false;
    }

    final enteredEmail = email.text.trim();

    if (!enteredEmail.contains('@') || !enteredEmail.contains('.')) {
      _showMessage('Please enter a valid business email.');
      return false;
    }

    if (!editingApplication) {
      if (password.text.length < 6) {
        _showMessage('Password must be at least 6 characters.');
        return false;
      }

      if (password.text != confirmPassword.text) {
        _showMessage('Passwords do not match.');
        return false;
      }
    }

    final capacity = int.tryParse(weeklyCapacity.text.trim());

    if (capacity == null || capacity <= 0 || capacity > 100000) {
      _showMessage('Please enter a valid weekly capacity.');
      return false;
    }

    if (businessType == null ||
        furniturePurpose == null ||
        minimumCondition == null ||
        transportation == null ||
        storage == null) {
      _showMessage('Please answer all required questions.');
      return false;
    }

    if (selectedCategories.isEmpty) {
      _showMessage('Select at least one furniture category.');
      return false;
    }

    if (selectedAreas.isEmpty) {
      _showMessage('Select at least one Jeddah area.');
      return false;
    }

    final link = supportingLink.text.trim();

    if (link.isNotEmpty) {
      final uri = Uri.tryParse(link);

      if (uri == null ||
          !uri.hasAuthority ||
          !['http', 'https'].contains(uri.scheme)) {
        _showMessage('Enter a valid website link.');
        return false;
      }
    }

    if (!acceptedTerms) {
      _showMessage('Please acknowledge the partnership terms.');
      return false;
    }

    return true;
  }

  Future<Map<String, dynamic>> _formData() async {
    final response = await ApiService.get('/categories');

    if (response is! List) {
      throw const ApiException('Unable to retrieve furniture categories.');
    }

    final categoryIds = <int>[];

    for (final selected in selectedCategories) {
      int? categoryId;

      for (final item in response) {
        if (item is! Map) continue;

        final name = item['category_name'].toString().trim().toLowerCase();

        if (name == selected.trim().toLowerCase()) {
          categoryId = int.tryParse(item['category_id'].toString());
          break;
        }
      }

      if (categoryId == null) {
        throw ApiException('$selected is not available in the backend.');
      }

      categoryIds.add(categoryId);
    }

    return {
      'company_name': businessName.text.trim(),
      'contact_name': contactName.text.trim(),
      'company_address': businessAddress.text.trim(),
      'city': 'Jeddah',
      'weekly_capacity': int.parse(weeklyCapacity.text.trim()),
      'business_type': businessType,
      'furniture_purpose': furniturePurpose,
      'minimum_condition': minimumCondition,
      'transportation': transportation,
      'storage': storage,
      'service_area': _areaValue(),
      'category_ids': categoryIds,
      'commercial_registration': registrationNumber.text.trim(),
      'supporting_link': supportingLink.text.trim(),
      'terms_accepted': acceptedTerms,
    };
  }

  Future<void> _submit() async {
    if (!_validate()) return;

    setState(() => loading = true);

    try {
      if (editingApplication) {
        await _resubmit();
      } else {
        await _register();
      }
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _register() async {
    final enteredEmail = email.text.trim();
    final enteredPassword = password.text;

    User? createdUser;
    bool applicationSaved = false;

    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: enteredEmail,
        password: enteredPassword,
      );

      createdUser = credential.user;

      if (createdUser == null) {
        throw Exception('Account creation failed.');
      }

      await ApiService.post('/users/sync', {
        'full_name': contactName.text.trim(),
        'phone': phone.text.trim(),
      });

      await ApiService.post('/partners/apply', await _formData());

      applicationSaved = true;

      await auth.signOut();

      if (!mounted) return;

      _clearRegistration();
      _clearLogin();

      setState(() {
        isLogin = true;
        editingApplication = false;
        applicationStatus = null;
        reviewMessage = null;
      });

      _showMessage(
        'Registration successful! '
        'Please log in to check your application status.',
      );
    } catch (error) {
      if (createdUser != null && !applicationSaved) {
        try {
          await auth.signOut();
        } catch (_) {}
      }

      rethrow;
    }
  }

  Future<void> _resubmit() async {
    _showMessage(
      'Application resubmission is not currently available. '
      'Please contact support.',
    );
  }

  Future<void> _refreshStatus() async {
    final user = auth.currentUser;

    if (user == null) {
      _openLogin();
      return;
    }

    setState(() => loading = true);

    try {
      final snapshot = await _application(user.uid);

      if (snapshot == null) {
        _showMessage('Partner application not found.');
        return;
      }

      final data = snapshot;

      if (!mounted) return;

      if (_isApproved(data)) {
        _openDashboard();
        return;
      }

      final status = (data['status'] ?? 'pending').toString();

      setState(() {
        applicationStatus = status;
        reviewMessage = data['reviewMessage']?.toString();
        editingApplication = false;
      });

      if (status == 'rejected' || status == 'more_info') {
        _fillApplication(data);
      }
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _enterDashboard() async {
    final user = auth.currentUser;

    if (user == null) {
      _showMessage('Please log in again.');
      _openLogin();
      return;
    }

    setState(() => loading = true);

    try {
      final snapshot = await _application(user.uid);

      if (snapshot == null) {
        throw Exception('Partner application not found.');
      }

      final data = snapshot;

      if (!mounted) return;

      if (_isApproved(data)) {
        _openDashboard();
      } else {
        setState(() {
          applicationStatus = (data['status'] ?? 'pending').toString();
          reviewMessage = data['reviewMessage']?.toString();
        });

        _showMessage('Your application is not currently approved.');
      }
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _logout() async {
    setState(() => loading = true);

    try {
      await auth.signOut();

      if (!mounted) return;

      _clearRegistration();
      _clearLogin();

      setState(() {
        isLogin = true;
        editingApplication = false;
        applicationStatus = null;
        reviewMessage = null;
      });
    } catch (error) {
      _showMessage(_errorMessage(error));
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (applicationStatus == null && isLogin && !editingApplication) {
      return Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: _loginForm(),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 840),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (applicationStatus != null && !editingApplication)
                          _statusScreen()
                        else if (isLogin && !editingApplication)
                          _loginForm()
                        else
                          _registrationForm(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: const Row(
            children: [
              Icon(Icons.business_rounded, color: blue, size: 42),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Partner Portal',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: darkText,
                      ),
                    ),
                    Text(
                      'Baddel furniture collection partners',
                      style: TextStyle(color: grayText),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loginForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            color: blue,
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Icon(
            Icons.business_rounded,
            color: Colors.white,
            size: 40,
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Partner Portal',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: darkText,
            fontSize: 30,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),
        const Text(
          'Baddel furniture collection partners',
          textAlign: TextAlign.center,
          style: TextStyle(color: grayText, fontSize: 15),
        ),
        const SizedBox(height: 36),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE5E7EB)),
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
                  color: darkText,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Sign in to manage your partner account.',
                style: TextStyle(color: grayText, fontSize: 13),
              ),
              const SizedBox(height: 25),
              _field(
                loginEmail,
                'Business email',
                Icons.email_outlined,
                type: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),
              _field(
                loginPassword,
                'Password',
                Icons.lock_outline,
                obscure: !showLoginPassword,
                suffix: IconButton(
                  icon: Icon(
                    showLoginPassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: grayText,
                  ),
                  onPressed: loading
                      ? null
                      : () {
                          setState(() {
                            showLoginPassword = !showLoginPassword;
                          });
                        },
                ),
              ),
              const SizedBox(height: 24),
              _button('Log In', _login),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: loading ? null : _openRegistration,
                  style: TextButton.styleFrom(foregroundColor: darkBlue),
                  child: const Text(
                    "Don't have an account? Register your business",
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        TextButton.icon(
          onPressed: loading ? null : _backToBaddel,
          icon: const Icon(Icons.arrow_back, size: 19),
          label: const Text('Back to Baddel'),
          style: TextButton.styleFrom(foregroundColor: darkBlue),
        ),
      ],
    );
  }

  Widget _registrationForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          editingApplication ? 'Edit Your Application' : 'Business Information',
        ),
        const SizedBox(height: 16),
        _field(businessName, 'Business name *', Icons.business),
        const SizedBox(height: 14),
        _field(contactName, 'Contact person name *', Icons.person_outline),
        const SizedBox(height: 14),
        _field(
          email,
          'Business email *',
          Icons.email_outlined,
          type: TextInputType.emailAddress,
          enabled: !editingApplication,
        ),
        const SizedBox(height: 14),
        if (!editingApplication) ...[
          _field(
            password,
            'Create password *',
            Icons.lock_outline,
            obscure: !showRegisterPassword,
            suffix: IconButton(
              onPressed: () {
                setState(() {
                  showRegisterPassword = !showRegisterPassword;
                });
              },
              icon: Icon(
                showRegisterPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _field(
            confirmPassword,
            'Confirm password *',
            Icons.lock_outline,
            obscure: !showConfirmPassword,
            suffix: IconButton(
              onPressed: () {
                setState(() {
                  showConfirmPassword = !showConfirmPassword;
                });
              },
              icon: Icon(
                showConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        _field(
          phone,
          'Phone number *',
          Icons.phone_outlined,
          type: TextInputType.phone,
        ),
        const SizedBox(height: 14),
        _field(
          businessAddress,
          'Business address *',
          Icons.location_on_outlined,
        ),
        const SizedBox(height: 14),
        _field(
          weeklyCapacity,
          'Weekly collection capacity (items) *',
          Icons.inventory_2_outlined,
          type: TextInputType.number,
        ),
        const SizedBox(height: 28),
        _heading('Partnership Questions'),
        const SizedBox(height: 20),
        _dropdown(
          '1. What type of business do you operate?',
          businessType,
          businessTypes,
          (value) {
            setState(() => businessType = value);
          },
        ),
        _dropdown(
          '2. What will you do with collected furniture?',
          furniturePurpose,
          furniturePurposes,
          (value) {
            setState(() => furniturePurpose = value);
          },
        ),
        _multiSelect(
          '3. Which furniture categories do you accept?',
          categories,
          selectedCategories,
        ),
        _choice(
          '4. What is the minimum furniture condition you accept?',
          const ['Any', 'Fair', 'Good', 'Excellent'],
          minimumCondition,
          (value) {
            setState(() => minimumCondition = value);
          },
        ),
        _areaQuestion(),
        _choice(
          '6. Do you have your own transportation?',
          const ['Yes', 'No', 'Sometimes'],
          transportation,
          (value) {
            setState(() => transportation = value);
          },
        ),
        _choice('7. Do you have storage space?', const ['Yes', 'No'], storage, (
          value,
        ) {
          setState(() => storage = value);
        }),
        _question(
          '8. Do you have a commercial registration number '
          'or other business verification?',
        ),
        const SizedBox(height: 10),
        _field(
          registrationNumber,
          'Registration number (optional)',
          Icons.verified_outlined,
        ),
        const SizedBox(height: 22),
        _question(
          '9. Can you provide a website, social media '
          'account, or business portfolio?',
        ),
        const SizedBox(height: 10),
        _field(
          supportingLink,
          'https://your-business-link.com',
          Icons.link,
          type: TextInputType.url,
        ),
        const SizedBox(height: 22),
        _question('10. Do you acknowledge Baddel partnership terms?'),
        const SizedBox(height: 12),
        _terms(),
        const SizedBox(height: 24),
        _button(
          editingApplication ? 'Resubmit Application' : 'Submit Application',
          _submit,
        ),
        if (editingApplication)
          Center(
            child: TextButton(
              onPressed: loading
                  ? null
                  : () {
                      setState(() {
                        editingApplication = false;
                      });
                    },
              child: const Text('Cancel Editing'),
            ),
          )
        else ...[
          const SizedBox(height: 12),
          Center(
            child: TextButton(
              onPressed: loading ? null : _openLogin,
              child: const Text('Already have an account? Log In'),
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: loading ? null : _backToBaddel,
              icon: const Icon(Icons.arrow_back, size: 19),
              label: const Text('Back to Baddel'),
              style: TextButton.styleFrom(foregroundColor: darkBlue),
            ),
          ),
        ],
      ],
    );
  }

  Widget _areaQuestion() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _question('5. Which areas of Jeddah do you collect furniture from?'),
          const SizedBox(height: 8),
          const Text(
            'Select one or more areas. '
            'All Jeddah covers the entire city.',
            style: TextStyle(color: grayText),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: areas.map((area) {
              final selected = selectedAreas.contains(area);

              return FilterChip(
                label: Text(area),
                selected: selected,
                selectedColor: blue,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : darkText,
                ),
                onSelected: loading
                    ? null
                    : (_) {
                        _toggleArea(area);
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _terms() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Proposed Baddel Partnership Model',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            'Baddel proposes a 10% commission based on the '
            'agreed furniture acquisition value for eligible '
            'resale or refurbishment collections. Final rates, '
            'eligible transactions, payment conditions, and '
            'exceptions require a separate partnership agreement. '
            'No payment is collected through this form.',
            style: TextStyle(color: grayText, height: 1.5),
          ),
          Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              value: acceptedTerms,
              activeColor: blue,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: loading
                  ? null
                  : (value) {
                      setState(() {
                        acceptedTerms = value ?? false;
                      });
                    },
              title: const Text(
                'I acknowledge the proposed partnership terms '
                'and agree to have my application reviewed. '
                'Final approval requires a separate agreement.',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusScreen() {
    final status = applicationStatus;

    String title;
    String description;
    IconData icon;
    Color color;

    switch (status) {
      case 'pending':
        title = 'Application Under Review';
        description =
            'Your application has been submitted '
            'and is waiting for administrator review.';
        icon = Icons.hourglass_top;
        color = Colors.orange;
        break;

      case 'rejected':
        title = 'Application Not Approved';
        description = 'You can edit your information and submit it again.';
        icon = Icons.cancel_outlined;
        color = Colors.red;
        break;

      case 'more_info':
        title = 'More Information Required';
        description =
            'Please review the admin feedback '
            'and update your application.';
        icon = Icons.info_outline;
        color = Colors.orange;
        break;

      case 'approved':
        title = 'Application Approved!';
        description =
            'Congratulations! Your business application '
            'has been approved. You can now access '
            'your partner dashboard.';
        icon = Icons.verified_outlined;
        color = blue;
        break;

      default:
        title = 'Application Status';
        description = 'Please contact support for more information.';
        icon = Icons.info_outline;
        color = grayText;
    }

    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 55),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: grayText),
          ),
          if (reviewMessage != null && reviewMessage!.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Admin feedback:\n$reviewMessage'),
            ),
          ],
          const SizedBox(height: 24),
          if (status == 'rejected' || status == 'more_info') ...[
            _button('Edit and Resubmit', () async {
              setState(() {
                editingApplication = true;
                isLogin = false;
              });
            }),
            const SizedBox(height: 12),
          ],

          // APPROVED: ENTER DASHBOARD.
          // OTHER STATUSES: REFRESH STATUS.
          _button(
            status == 'approved' ? 'Enter Dashboard' : 'Refresh Status',
            status == 'approved' ? _enterDashboard : _refreshStatus,
          ),

          const SizedBox(height: 8),
          TextButton(
            onPressed: loading ? null : _logout,
            child: const Text('Log Out'),
          ),
          TextButton.icon(
            onPressed: loading ? null : _backToBaddel,
            icon: const Icon(Icons.arrow_back, size: 19),
            label: const Text('Back to Baddel'),
            style: TextButton.styleFrom(foregroundColor: darkBlue),
          ),
        ],
      ),
    );
  }

  Widget _heading(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: darkText,
      ),
    );
  }

  Widget _question(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: darkText,
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint,
    IconData icon, {
    TextInputType? type,
    bool obscure = false,
    bool enabled = true,
    Widget? suffix,
  }) {
    return TextField(
      controller: controller,
      keyboardType: type,
      obscureText: obscure,
      enabled: enabled && !loading,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: blue, width: 1.5),
        ),
      ),
    );
  }

  Widget _dropdown(
    String title,
    String? value,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _question(title),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            itemHeight: null,
            initialValue: options.contains(value) ? value : null,
            decoration: InputDecoration(
              hintText: 'Select an option',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            items: options.map((option) {
              return DropdownMenuItem<String>(
                value: option,
                child: Text(option),
              );
            }).toList(),
            onChanged: loading ? null : onChanged,
          ),
        ],
      ),
    );
  }

  Widget _choice(
    String title,
    List<String> options,
    String? selected,
    ValueChanged<String> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _question(title),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((option) {
              final active = selected == option;

              return ChoiceChip(
                label: Text(option),
                selected: active,
                selectedColor: blue,
                showCheckmark: false,
                labelStyle: TextStyle(color: active ? Colors.white : darkText),
                onSelected: loading
                    ? null
                    : (_) {
                        onChanged(option);
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _multiSelect(
    String title,
    List<String> options,
    Set<String> selected,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _question(title),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((option) {
              final active = selected.contains(option);

              return FilterChip(
                label: Text(option),
                selected: active,
                selectedColor: blue,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(color: active ? Colors.white : darkText),
                onSelected: loading
                    ? null
                    : (value) {
                        setState(() {
                          if (value) {
                            selected.add(option);
                          } else {
                            selected.remove(option);
                          }
                        });
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _button(String label, Future<void> Function() onPressed) {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'partner');
}
