import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';

import 'package:flutter/material.dart';

class AddressEditor {
  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  static Future<void> show(BuildContext context, String uid) async {
    Map<String, dynamic>? savedAddress;
    int? backendAddressId;

    try {
      final response = await ApiService.get('/addresses');

      if (response is! List) {
        throw const ApiException('Invalid address response.');
      }

      if (response.isNotEmpty) {
        savedAddress = Map<String, dynamic>.from(response.first as Map);

        backendAddressId = int.tryParse(savedAddress['address_id'].toString());

        if (backendAddressId == null) {
          throw const ApiException('Invalid address ID.');
        }
      }
    } catch (error) {
      if (!context.mounted) return;

      _showPortalToast(
        context,
        SnackBar(content: Text('Could not load address: $error')),
      );
      return;
    }

    if (!context.mounted) return;

    final cityController = TextEditingController(
      text: savedAddress?['city']?.toString() ?? '',
    );

    final districtController = TextEditingController(
      text: savedAddress?['district']?.toString() ?? '',
    );

    final streetController = TextEditingController(
      text: savedAddress?['street']?.toString() ?? '',
    );

    final buildingController = TextEditingController(
      text: savedAddress?['building']?.toString() ?? '',
    );

    final instructionsController = TextEditingController(
      text: savedAddress?['instructions']?.toString() ?? '',
    );

    final formKey = GlobalKey<FormState>();
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              Future<void> saveAddress() async {
                if (!(formKey.currentState?.validate() ?? false)) {
                  return;
                }

                setDialogState(() => saving = true);

                try {
                  final payload = <String, dynamic>{
                    'city': cityController.text.trim(),
                    'district': districtController.text.trim(),
                    'street': streetController.text.trim(),
                    'building': buildingController.text.trim(),
                    'instructions': instructionsController.text.trim(),
                  };

                  final dynamic response;

                  if (backendAddressId == null) {
                    response = await ApiService.post('/addresses', payload);
                  } else {
                    response = await ApiService.patch(
                      '/addresses/$backendAddressId',
                      payload,
                    );
                  }

                  if (response is! Map || response['address'] is! Map) {
                    throw const ApiException('Invalid address save response.');
                  }

                  backendAddressId = int.tryParse(
                    response['address']['address_id'].toString(),
                  );

                  if (backendAddressId == null) {
                    throw const ApiException('Invalid saved address ID.');
                  }

                  if (!dialogContext.mounted) return;

                  Navigator.pop(dialogContext);

                  if (context.mounted) {
                    _showPortalToast(
                      context,
                      const SnackBar(
                        content: Text('Address updated successfully!'),
                        backgroundColor: darkGreen,
                      ),
                    );
                  }
                } catch (error) {
                  if (!dialogContext.mounted) return;

                  setDialogState(() => saving = false);

                  _showPortalToast(
                    dialogContext,
                    SnackBar(content: Text('Could not save address: $error')),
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
                    Icon(
                      Icons.location_on_outlined,
                      color: darkGreen,
                      size: 26,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'My Address',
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
                            'Manage your pickup address below.',
                            style: TextStyle(color: grayText, fontSize: 13),
                          ),

                          const SizedBox(height: 22),

                          _addressField(
                            controller: cityController,
                            label: 'City',
                            icon: Icons.location_city_outlined,
                            hint: 'e.g. Jeddah',
                            maxLength: 100,
                          ),

                          const SizedBox(height: 16),

                          _addressField(
                            controller: districtController,
                            label: 'District',
                            icon: Icons.map_outlined,
                            hint: 'e.g. Al Rawdah',
                            maxLength: 100,
                          ),

                          const SizedBox(height: 16),

                          _addressField(
                            controller: streetController,
                            label: 'Street',
                            icon: Icons.route_outlined,
                            hint: 'Enter street name',
                            maxLength: 200,
                          ),

                          const SizedBox(height: 16),

                          _addressField(
                            controller: buildingController,
                            label: 'Building Number',
                            icon: Icons.home_outlined,
                            hint: 'Enter building number',
                            maxLength: 50,
                          ),

                          const SizedBox(height: 16),

                          _addressField(
                            controller: instructionsController,
                            label: 'Pickup Instructions',
                            icon: Icons.notes_outlined,
                            hint: 'Apartment, floor, or landmark',
                            maxLength: 500,
                            requiredField: false,
                            maxLines: 3,
                          ),

                          const SizedBox(height: 12),

                          const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: grayText,
                                size: 16,
                              ),
                              SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'This address will be used for your '
                                  'furniture collection requests.',
                                  style: TextStyle(
                                    color: grayText,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 24),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: saving ? null : saveAddress,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: darkGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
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
      cityController.dispose();
      districtController.dispose();
      streetController.dispose();
      buildingController.dispose();
      instructionsController.dispose();
    }
  }

  static InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: darkGreen, size: 21),
      filled: true,
      fillColor: background,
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
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent, width: 2),
      ),
    );
  }

  static Widget _addressField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
    required int maxLength,
    bool requiredField = true,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      textCapitalization: TextCapitalization.words,
      decoration: _inputDecoration(
        label: label,
        icon: icon,
        hint: hint,
      ).copyWith(counterText: ''),
      validator: (value) {
        final text = value?.trim() ?? '';

        if (requiredField && text.isEmpty) {
          return 'Please enter $label';
        }

        if (text.length > maxLength) {
          return '$label is too long';
        }

        return null;
      },
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
