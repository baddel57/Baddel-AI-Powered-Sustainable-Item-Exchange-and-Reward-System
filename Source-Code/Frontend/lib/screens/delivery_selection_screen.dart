import '../core/layout/app_toast.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/services/api_service.dart';
import '../core/services/collection_service.dart';

import 'submission_confirmation_screen.dart';

class DeliverySelectionScreen extends StatefulWidget {
  final int? furnitureId;

  const DeliverySelectionScreen({super.key, this.furnitureId});

  @override
  State<DeliverySelectionScreen> createState() =>
      _DeliverySelectionScreenState();
}

class _DeliverySelectionScreenState extends State<DeliverySelectionScreen> {
  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color background = Color(0xFFFAFBFC);

  final _formKey = GlobalKey<FormState>();

  final cityController = TextEditingController();
  final districtController = TextEditingController();
  final streetController = TextEditingController();
  final buildingController = TextEditingController();
  final instructionsController = TextEditingController();

  bool loadingAddress = true;
  bool savingSubmission = false;
  String? addressError;

  int? savedAddressId;
  Map<String, dynamic>? savedAddress;
  bool addressLoaded = false;

  @override
  void initState() {
    super.initState();
    loadSavedAddress();
  }

  Future<void> loadSavedAddress() async {
    if (FirebaseAuth.instance.currentUser == null) {
      if (!mounted) return;

      setState(() {
        loadingAddress = false;
        addressError = 'Please sign in first.';
      });

      return;
    }

    try {
      final response = await ApiService.get('/addresses');

      if (response is! List) {
        throw const ApiException('Invalid address response.');
      }

      if (!mounted) return;

      if (response.isNotEmpty) {
        final address = Map<String, dynamic>.from(response.first as Map);

        final id = int.tryParse(address['address_id'].toString());

        if (id == null || id <= 0) {
          throw const ApiException('Invalid address ID.');
        }

        savedAddressId = id;
        savedAddress = address;

        cityController.text = address['city']?.toString() ?? '';

        districtController.text = address['district']?.toString() ?? '';

        streetController.text = address['street']?.toString() ?? '';

        buildingController.text = address['building']?.toString() ?? '';

        instructionsController.text = address['instructions']?.toString() ?? '';
      }

      setState(() {
        addressLoaded = true;
        loadingAddress = false;
        addressError = null;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        addressLoaded = false;
        loadingAddress = false;
        addressError = 'Could not load saved address.';
      });
    }
  }

  Future<int> resolvePickupAddress() async {
    final payload = <String, dynamic>{
      'city': cityController.text.trim(),
      'district': districtController.text.trim(),
      'street': streetController.text.trim(),
      'building': buildingController.text.trim(),
      'instructions': instructionsController.text.trim(),
    };

    final previous = savedAddress;

    final unchanged =
        previous != null &&
        payload.entries.every(
          (entry) =>
              (previous[entry.key]?.toString().trim() ?? '') == entry.value,
        );

    if (unchanged && savedAddressId != null) {
      return savedAddressId!;
    }

    // Create a separate address when the pickup location changes.
    // Do not overwrite addresses used by earlier requests.
    final response = await ApiService.post('/addresses', payload);

    if (response is! Map || response['address'] is! Map) {
      throw const ApiException('Invalid address save response.');
    }

    final address = Map<String, dynamic>.from(response['address'] as Map);

    final id = int.tryParse(address['address_id'].toString());

    if (id == null || id <= 0) {
      throw const ApiException('Invalid saved address ID.');
    }

    savedAddressId = id;
    savedAddress = address;

    return id;
  }

  Future<void> continueSubmission() async {
    if (savingSubmission || loadingAddress) return;

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _showPortalToast(
        context,
        const SnackBar(content: Text('Please sign in first.')),
      );

      return;
    }

    final furnitureId = widget.furnitureId;

    if (furnitureId == null || furnitureId <= 0 || furnitureId > 2147483647) {
      _showPortalToast(
        context,
        const SnackBar(
          content: Text('Please complete your furniture assessment first.'),
        ),
      );

      return;
    }

    if (!addressLoaded) {
      _showPortalToast(
        context,
        const SnackBar(
          content: Text(
            'Could not verify your saved address. Please reopen this screen.',
          ),
        ),
      );

      return;
    }

    setState(() {
      savingSubmission = true;
    });

    try {
      final profileResponse = await ApiService.get('/users/me');

      if (!mounted) return;

      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw const ApiException('Your account has changed.');
      }

      if (profileResponse is! Map) {
        throw const ApiException('Could not verify your profile.');
      }

      final profile = profileResponse['user'] is Map
          ? profileResponse['user'] as Map
          : profileResponse;

      final customerName = profile['full_name']?.toString().trim() ?? '';

      final customerPhone = profile['phone']?.toString().trim() ?? '';

      final normalizedPhone = customerPhone.replaceAll(RegExp(r'[\s()-]'), '');

      final validPhone =
          RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalizedPhone) &&
          customerPhone.length <= 20;

      if (customerName.isEmpty || !validPhone) {
        _showPortalToast(
          context,
          const SnackBar(
            content: Text(
              'Please open your profile and save your full name '
              'and a valid phone number before requesting collection.',
            ),
            duration: Duration(seconds: 6),
          ),
        );

        return;
      }

      final addressId = await resolvePickupAddress();

      if (!mounted) return;

      if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
        throw const ApiException('Your account has changed.');
      }

      await CollectionService.createRequest(
        furnitureId: furnitureId,
        addressId: addressId,
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const SubmissionConfirmationScreen(
            collectionMethod: 'Partner Collection',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      _showPortalToast(
        context,
        SnackBar(
          content: Text('Submission could not be saved: $error'),
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          savingSubmission = false;
        });
      }
    }
  }

  @override
  void dispose() {
    cityController.dispose();
    districtController.dispose();
    streetController.dispose();
    buildingController.dispose();
    instructionsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        title: const Text(
          'Collection Method',
          style: TextStyle(
            color: darkText,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: savingSubmission ? null : () => Navigator.pop(context),
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: darkText,
            size: 21,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 30, 22, 35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'How will your item be collected?',
                          style: TextStyle(
                            color: darkText,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'A recycling partner will collect '
                          'your item from your pickup location.',
                          style: TextStyle(
                            color: grayText,
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 32),

                        // PARTNER COLLECTION
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF8F3),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: green, width: 2),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDEF2E8),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Icon(
                                  Icons.local_shipping_outlined,
                                  color: darkGreen,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 15),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Partner Collection',
                                      style: TextStyle(
                                        color: darkText,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(height: 7),
                                    Text(
                                      'A recycling partner will '
                                      'collect the item from '
                                      'your location.',
                                      style: TextStyle(
                                        color: grayText,
                                        fontSize: 13,
                                        height: 1.45,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(
                                Icons.check_circle_rounded,
                                color: darkGreen,
                                size: 25,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 30),

                        const Wrap(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              color: darkGreen,
                              size: 25,
                            ),
                            SizedBox(width: 9),
                            Text(
                              'Pickup Location',
                              style: TextStyle(
                                color: darkText,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Your saved address is loaded '
                          'automatically. You can edit it '
                          'for this collection request.',
                          style: TextStyle(
                            color: grayText,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 18),

                        if (loadingAddress)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: CircularProgressIndicator(color: green),
                            ),
                          )
                        else ...[
                          if (addressError != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Text(
                                addressError!,
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          Form(
                            key: _formKey,
                            child: Column(
                              children: [
                                _addressField(
                                  controller: cityController,
                                  label: 'City',
                                  hint: 'e.g. Jeddah',
                                  icon: Icons.location_city_outlined,
                                  maxLength: 100,
                                ),
                                const SizedBox(height: 14),
                                _addressField(
                                  controller: districtController,
                                  label: 'District',
                                  hint: 'e.g. Al Rawdah',
                                  icon: Icons.map_outlined,
                                  maxLength: 100,
                                ),
                                const SizedBox(height: 14),
                                _addressField(
                                  controller: streetController,
                                  label: 'Street Address',
                                  hint: 'Enter your street name',
                                  icon: Icons.add_road_outlined,
                                  maxLength: 200,
                                ),
                                const SizedBox(height: 14),
                                _addressField(
                                  controller: buildingController,
                                  label: 'Building Number',
                                  hint: 'Enter building number',
                                  icon: Icons.apartment_outlined,
                                  maxLength: 50,
                                ),
                                const SizedBox(height: 14),
                                _addressField(
                                  controller: instructionsController,
                                  label: 'Pickup Instructions',
                                  hint: 'Apartment, floor, or landmarks',
                                  icon: Icons.edit_note_outlined,
                                  requiredField: false,
                                  maxLines: 3,
                                  maxLength: 500,
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 30),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF8F3),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFD7EDE2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Wrap(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    color: darkGreen,
                                    size: 22,
                                  ),
                                  SizedBox(width: 9),
                                  Text(
                                    'What happens next?',
                                    style: TextStyle(
                                      color: darkGreen,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _infoStep(
                                '1',
                                'Your request is saved with '
                                    'a pending status.',
                              ),
                              const SizedBox(height: 13),
                              _infoStep(
                                '2',
                                'Your request becomes available '
                                    'for collection partners to review.',
                              ),
                              const SizedBox(height: 13),
                              _infoStep(
                                '3',
                                'Points will be awarded only '
                                    'after collection and verification.',
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 32),

                        SizedBox(
                          width: double.infinity,
                          height: 62,
                          child: ElevatedButton(
                            onPressed: savingSubmission || loadingAddress
                                ? null
                                : continueSubmission,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: green.withValues(
                                alpha: 0.5,
                              ),
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: savingSubmission
                                ? const SizedBox(
                                    width: 25,
                                    height: 25,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 3,
                                    ),
                                  )
                                : const Wrap(
                                    alignment: WrapAlignment.center,
                                    children: [
                                      Text(
                                        'Submit Collection Request',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 21,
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
    );
  }

  Widget _addressField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool requiredField = true,
    int maxLines = 1,
    required int maxLength,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !savingSubmission,
      maxLines: maxLines,
      maxLength: maxLength,
      textCapitalization: TextCapitalization.words,
      validator: (value) {
        final text = value?.trim() ?? '';

        if (requiredField && text.isEmpty) {
          return 'Please enter your $label';
        }

        if (text.length > maxLength) {
          return '$label is too long';
        }

        return null;
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: darkGreen),
        filled: true,
        fillColor: Colors.white,
        alignLabelWithHint: maxLines > 1,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: green, width: 2),
        ),
      ),
    );
  }

  Widget _infoStep(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 25,
          height: 25,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFFDEF2E8),
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: const TextStyle(
              color: darkGreen,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF53615A),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
