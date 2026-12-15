import '../core/layout/app_toast.dart';
import '../core/layout/responsive_layout.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/services/furniture_service.dart';
import '../core/services/assessment_service.dart';
import 'detection_result_screen.dart';
import 'ai_processing_screen.dart';
import 'assessment_under_review_screen.dart';

class SubmitFurnitureScreen extends StatefulWidget {
  final int? existingFurnitureId;

  final bool resumeSavedImages;

  const SubmitFurnitureScreen({
    super.key,
    this.existingFurnitureId,
    this.resumeSavedImages = false,
  });

  @override
  State<SubmitFurnitureScreen> createState() => _SubmitFurnitureScreenState();
}

class _SubmitFurnitureScreenState extends State<SubmitFurnitureScreen> {
  static const Color green = Color(0xFF7DC9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color borderColor = Color(0xFFE5E7EB);
  static const Color background = Color(0xFFFAFBFC);

  final ImagePicker _picker = ImagePicker();

  Uint8List? mainPhoto;
  Uint8List? backPhoto;
  Uint8List? damagePhoto;

  bool uploading = false;
  int? furnitureId;

  bool retryPrepared = false;

  bool restoringImages = false;
  bool restoreFailed = false;

  final Set<int> savedPositions = {};

  @override
  void initState() {
    super.initState();

    if (widget.resumeSavedImages) {
      restoreSavedImages();
    }
  }

  Future<void> restoreSavedImages() async {
    if (restoringImages) return;

    setState(() {
      restoringImages = true;
      restoreFailed = false;
    });

    try {
      final id = widget.existingFurnitureId;

      if (id == null || id <= 0 || id > 2147483647) {
        throw StateError('Invalid furniture ID.');
      }

      final response = await FurnitureService.getImages(id);

      final dynamic records = response is Map ? response['images'] : response;

      if (records is! List || records.length > 3) {
        throw StateError('Invalid saved images.');
      }

      final restored = <Uint8List>[];
      final imageIds = <int>{};

      for (final record in records) {
        if (record is! Map) {
          throw StateError('Invalid image record.');
        }

        final imageId = int.tryParse(record['image_id'].toString());

        if (imageId == null || imageId <= 0 || !imageIds.add(imageId)) {
          throw StateError('Invalid saved image ID.');
        }

        final bytes = await AssessmentService.getFurniturePhoto(
          furnitureId: id,
          imageId: imageId,
        );

        restored.add(bytes);
      }

      if (!mounted) return;

      setState(() {
        mainPhoto = restored.isNotEmpty ? restored[0] : null;

        backPhoto = restored.length > 1 ? restored[1] : null;

        damagePhoto = restored.length > 2 ? restored[2] : null;

        savedPositions
          ..clear()
          ..addAll(List<int>.generate(restored.length, (index) => index));

        photoNames.clear();

        if (restored.length >= 2) {
          furnitureId = id;
        }

        restoringImages = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        restoringImages = false;
        restoreFailed = true;
      });

      _showPortalToast(
        context,
        const SnackBar(
          content: Text(
            'Could not restore saved images. Reopen this request to try again.',
          ),
        ),
      );
    }
  }

  Future<int> prepareFurniture() async {
    final existingId = widget.existingFurnitureId;

    if (existingId == null) {
      return FurnitureService.createDraft();
    }

    if (existingId <= 0 || existingId > 2147483647) {
      throw Exception('Invalid furniture ID.');
    }

    if (widget.resumeSavedImages) {
      return existingId;
    }

    if (!retryPrepared) {
      await AssessmentService.retryAssessment(existingId);
      retryPrepared = true;
    }

    return existingId;
  }

  final Map<int, String> photoNames = {};

  Future<void> pickPhoto(int position) async {
    if (uploading ||
        restoringImages ||
        restoreFailed ||
        furnitureId != null ||
        savedPositions.contains(position)) {
      return;
    }

    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (image == null || !mounted) return;

      final bytes = await image.readAsBytes();

      if (!mounted ||
          uploading ||
          restoringImages ||
          restoreFailed ||
          furnitureId != null ||
          savedPositions.contains(position)) {
        return;
      }

      final extension = image.name.split('.').last.toLowerCase();

      if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
        throw Exception('Please select a JPG, PNG or WEBP image.');
      }

      if (bytes.length > 5 * 1024 * 1024) {
        throw Exception('Image must not exceed 5 MB.');
      }

      setState(() {
        photoNames[position] = image.name;

        if (position == 0) {
          mainPhoto = bytes;
        } else if (position == 1) {
          backPhoto = bytes;
        } else {
          damagePhoto = bytes;
        }
      });
    } catch (error) {
      if (!mounted) return;

      _showPortalToast(context, SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> analyseItem() async {
    if (uploading || restoringImages) return;

    if (restoreFailed) {
      await restoreSavedImages();
      return;
    }

    if (furnitureId == null && (mainPhoto == null || backPhoto == null)) {
      _showPortalToast(
        context,
        const SnackBar(content: Text('Please add the required images first.')),
      );
      return;
    }

    setState(() => uploading = true);

    int? newDraftId;
    bool imagesSaved = furnitureId != null;

    try {
      if (furnitureId == null) {
        final draftId = await prepareFurniture();

        if (widget.existingFurnitureId == null) {
          newDraftId = draftId;
        }

        final photos = [mainPhoto, backPhoto, damagePhoto];

        if (widget.existingFurnitureId != null && !widget.resumeSavedImages) {
          final response = await FurnitureService.getImages(draftId);

          final dynamic records = response is Map
              ? response['images']
              : response;

          if (records is! List) {
            throw Exception('Unable to verify existing images.');
          }

          for (final record in records) {
            if (record is! Map) {
              throw Exception('Invalid saved image.');
            }

            final imageId = int.tryParse(record['image_id'].toString());

            if (imageId == null || imageId <= 0) {
              throw Exception('Invalid saved image ID.');
            }

            await FurnitureService.deleteImage(draftId, imageId);
          }
        }

        for (int i = 0; i < photos.length; i++) {
          final photo = photos[i];

          if (photo != null && !savedPositions.contains(i)) {
            await FurnitureService.uploadPhoto(draftId, photo, photoNames[i]!);

            if (widget.resumeSavedImages) {
              savedPositions.add(i);
            }
          }
        }

        furnitureId = draftId;
        imagesSaved = true;
      }

      if (!mounted) return;

      final navigator = Navigator.of(context);

      final analysisCompleted = ValueNotifier<bool>(false);

      final processingRoute = MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: false,
          child: AiProcessingScreen(analysisCompleted: analysisCompleted),
        ),
      );

      navigator.push(processingRoute);

      late final Map<String, dynamic> result;

      try {
        result = await AssessmentService.analyzeFurniture(furnitureId!);

        if (navigator.mounted && processingRoute.isActive) {
          analysisCompleted.value = true;

          await Future<void>.delayed(const Duration(milliseconds: 2800));
        }
      } finally {
        if (navigator.mounted && processingRoute.isActive) {
          navigator.removeRoute(processingRoute);
        }

        await processingRoute.completed;
        analysisCompleted.dispose();
      }

      if (!mounted) return;

      if (result['review_required'] == true) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const AssessmentUnderReviewScreen(),
          ),
        );
      } else {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => DetectionResultScreen(result: result),
          ),
        );
      }
    } catch (error) {
      bool cleanupFailed = false;

      if (widget.resumeSavedImages && !imagesSaved && mounted) {
        await restoreSavedImages();
      }

      // Only clean up a newly created, incomplete upload.
      // Never delete furniture after assessment has started.
      if (!imagesSaved && newDraftId != null) {
        try {
          final result = await FurnitureService.deleteDraft(newDraftId);
          cleanupFailed = result is Map && result['warning'] != null;
        } catch (_) {
          cleanupFailed = true;
        }
      }

      if (!mounted) return;

      _showPortalToast(
        context,
        SnackBar(
          content: Text(
            imagesSaved
                ? 'Your images are saved. Assessment could not be completed. '
                      'Check My Requests before trying again. $error'
                : cleanupFailed
                ? 'Upload failed. Draft or storage cleanup may be required.'
                : widget.existingFurnitureId != null
                ? 'Resubmission failed. Your furniture record is saved. Please try again.'
                : 'Upload failed: $error',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => uploading = false);
      }
    }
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
          'Add Images',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: uploading ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: borderColor),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Show us your item',
                          style: TextStyle(
                            color: darkText,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          'Add clear images from different angles so Baddel can analyze your furniture and estimate its condition.',
                          style: TextStyle(
                            color: grayText,
                            fontSize: 15,
                            height: 1.55,
                          ),
                        ),

                        const SizedBox(height: 16),
                        const Text(
                          'Add two required images · Detail image is optional',
                          style: TextStyle(
                            color: darkGreen,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ResponsiveCards(
                          children: [
                            _photoSection(
                              number: '1',
                              title: 'Main / Front view',
                              description:
                                  'Take a clear image showing the full item.',
                              requiredPhoto: true,
                              image: mainPhoto,
                              onTap: () {
                                pickPhoto(0);
                              },
                            ),

                            _photoSection(
                              number: '2',
                              title: 'Back and side views',
                              description: 'Show another angle to help us understand the item better.',
                              requiredPhoto: true,
                              image: backPhoto,
                              onTap: () {
                                pickPhoto(1);
                              },
                            ),

                            _photoSection(
                              number: '3',
                              title: 'Visible damage & details',
                              description: 'Add a close-up of scratches, stains, cracks, or other visible damage.',
                              requiredPhoto: false,
                              image: damagePhoto,
                              onTap: () {
                                pickPhoto(2);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 30),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF8F3),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFD8EEE3)),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                children: [
                                  Icon(
                                    Icons.lightbulb_outline_rounded,
                                    color: darkGreen,
                                    size: 23,
                                  ),
                                  SizedBox(width: 9),
                                  Text(
                                    'Image Tips',
                                    style: TextStyle(
                                      color: darkGreen,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 15),
                              _Tip(
                                text:
                                    'Use good lighting and avoid dark images.',
                              ),
                              SizedBox(height: 10),
                              _Tip(
                                text: 'Make sure the whole item is visible.',
                              ),
                              SizedBox(height: 10),
                              _Tip(text: 'Show any visible damage clearly.'),
                              SizedBox(height: 10),
                              _Tip(
                                text: 'Avoid blurry images or heavy filters.',
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 30),

                        SizedBox(
                          width: double.infinity,
                          height: 62,
                          child: ElevatedButton(
                            onPressed: uploading ? null : analyseItem,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shadowColor: const Color(0x332F6B52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                Icon(Icons.auto_awesome_rounded, size: 23),
                                SizedBox(width: 10),
                                Text(
                                  uploading ? 'Processing...' : 'Analyse Item',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 21),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 15),

                        const Center(
                          child: Text(
                            'Your images are only used to analyze the submitted item.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 12,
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

  Widget _photoSection({
    required String number,
    required String title,
    required String description,
    required bool requiredPhoto,
    required Uint8List? image,
    required VoidCallback onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.sizeOf(context).width >= 1000 ? 80 : 0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFFDEF2E8),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  number,
                  style: const TextStyle(
                    color: darkGreen,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: const TextStyle(
                              color: darkText,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          requiredPhoto ? 'Required' : 'Optional',
                          style: TextStyle(
                            color: requiredPhoto ? darkGreen : grayText,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      description,
                      style: const TextStyle(
                        color: grayText,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: double.infinity,
            height: 190,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: image == null ? const Color(0xFFD5DBD8) : green,
                width: image == null ? 1.3 : 2,
              ),
            ),
            child: image == null
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDF8F2),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.add_a_photo_outlined,
                          color: darkGreen,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 13),
                      const Text(
                        'Add Image',
                        style: TextStyle(
                          color: darkText,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Tap to choose an image',
                        style: TextStyle(color: grayText, fontSize: 12),
                      ),
                    ],
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(image, fit: BoxFit.cover),
                        Positioned(
                          right: 12,
                          top: 12,
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              onPressed: onTap,
                              icon: const Icon(
                                Icons.edit_outlined,
                                color: darkGreen,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                        const Positioned(
                          left: 12,
                          bottom: 12,
                          child: _AddedBadge(),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _Tip extends StatelessWidget {
  final String text;

  const _Tip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF5CAD7D),
            size: 17,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF53615A),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _AddedBadge extends StatelessWidget {
  const _AddedBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Wrap(
          children: [
            Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF5CAD7D),
              size: 17,
            ),
            SizedBox(width: 6),
            Text(
              'Image added',
              style: TextStyle(
                color: Color(0xFF2F6B52),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
