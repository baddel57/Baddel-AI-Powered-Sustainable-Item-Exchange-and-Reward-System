import 'assessment_under_review_screen.dart';
import '../core/services/collection_service.dart';
import '../core/services/assessment_service.dart';
import 'assessment_request_details_screen.dart';
import 'delivery_selection_screen.dart';
import 'assessment_retry_screen.dart';
import 'submit_furniture_screen.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CollectionRequestsScreen extends StatefulWidget {
  static Future<List<Map<String, dynamic>>> loadRequests() =>
      _CollectionRequestsScreenState.loadAllRequests();

  static bool isFinished(Map<String, dynamic> data) =>
      _CollectionRequestsScreenState.isFinished(data);

  static String requestGroup(Map<String, dynamic> data) =>
      _CollectionRequestsScreenState.filterGroup(data);

  static String requestTitle(Map<String, dynamic> data) {
    final nested = data['furniture_assessment'];
    final assessment = nested is Map ? nested : data;
    final status = assessment['assessment_status']?.toString();

    if (status == 'review_cancelled') {
      return 'Cancelled Assessment';
    }

    if (data['request_kind'] == 'assessment' &&
        !['review_approved', 'assessment_completed'].contains(status)) {
      return _CollectionRequestsScreenState.assessmentStatusLabel(data);
    }

    final category =
        (assessment['category_name'] ?? assessment['detected_type'])
            ?.toString()
            .trim()
            .toLowerCase();

    switch (category) {
      case 'chair':
      case 'chairs':
        return 'Chair';
      case 'sofa':
      case 'sofas':
        return 'Sofa';
      case 'table':
      case 'tables':
        return 'Table';
      default:
        return 'Furniture Request';
    }
  }

  static String requestStatus(Map<String, dynamic> data) {
    if (data['request_kind'] == 'assessment') {
      return _CollectionRequestsScreenState.assessmentStatusLabel(data);
    }

    if (requestGroup(data) == 'Completed') {
      return 'Completed';
    }

    return _CollectionRequestsScreenState._statusLabel(
      data['status']?.toString().toLowerCase() ?? 'pending',
    );
  }

  final int? initialFurnitureId;
  final int? initialCollectionId;
  final bool? historyOnly;

  const CollectionRequestsScreen({
    super.key,
    this.initialFurnitureId,
    this.initialCollectionId,
    this.historyOnly,
  });

  @override
  State<CollectionRequestsScreen> createState() =>
      _CollectionRequestsScreenState();
}

class _CollectionRequestsScreenState extends State<CollectionRequestsScreen> {
  late Future<List<Map<String, dynamic>>> _requests;

  String selectedFilter = 'All';

  static bool isFinished(Map<String, dynamic> data) {
    final status = data['status']?.toString().toLowerCase();
    final assessment = data['assessment_status']?.toString().toLowerCase();

    if (data['request_kind'] == 'assessment') {
      return assessment == 'review_cancelled' ||
          status == 'cancelled' ||
          status == 'rejected';
    }

    return [
      'verified',
      'completed',
      'rejected',
      'declined',
      'cancelled',
    ].contains(status);
  }

  static String filterGroup(Map<String, dynamic> data) {
    final status = data['status']?.toString().toLowerCase();
    final assessment = data['assessment_status']?.toString().toLowerCase();

    if (assessment == 'review_cancelled' &&
        data['request_kind'] == 'assessment') {
      return 'Cancelled';
    }

    if (status == 'cancelled') return 'Cancelled';

    if (status == 'rejected' || status == 'declined') {
      return 'Rejected';
    }

    if (data['request_kind'] == 'assessment') {
      return 'Assessment';
    }

    switch (status) {
      case 'verified':
      case 'completed':
        return 'Completed';
      case 'accepted':
        return 'Accepted';
      case 'scheduled':
        return 'Scheduled';
      case 'collected':
        return 'Collected';
      default:
        return 'Pending';
    }
  }

  List<String> get availableFilters {
    if (widget.historyOnly == true) {
      return ['All', 'Completed', 'Rejected', 'Cancelled'];
    }

    if (widget.historyOnly == false) {
      return [
        'All',
        'Assessment',
        'Pending',
        'Accepted',
        'Scheduled',
        'Collected',
      ];
    }

    return [
      'All',
      'Assessment',
      'Pending',
      'Accepted',
      'Scheduled',
      'Collected',
      'Completed',
      'Rejected',
      'Cancelled',
    ];
  }

  Widget buildFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final filter in availableFilters)
          FilterChip(
            label: Text(filter),
            selected: selectedFilter == filter,
            selectedColor: const Color(0xFFDEF2E8),
            backgroundColor: Colors.white,
            checkmarkColor: const Color(0xFF2F6B52),
            labelStyle: TextStyle(
              color: selectedFilter == filter
                  ? const Color(0xFF2F6B52)
                  : grayText,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            onSelected: (_) {
              setState(() => selectedFilter = filter);
            },
          ),
      ],
    );
  }

  static Future<List<Map<String, dynamic>>> loadAllRequests() async {
    final results = await Future.wait([
      CollectionService.getRequests(),
      AssessmentService.getMyRequests(),
    ]);

    final collections = results[0];
    final furniture = results[1];

    final furnitureById = <String, Map<String, dynamic>>{
      for (final item in furniture) item['furniture_id'].toString(): item,
    };

    final collectionFurnitureIds = collections
        .where((item) => item['furniture_id'] != null)
        .map((item) => item['furniture_id'].toString())
        .toSet();

    final requests = <Map<String, dynamic>>[
      for (final collection in collections)
        {
          ...collection,
          'request_kind': 'collection',
          'furniture_assessment':
              furnitureById[collection['furniture_id'].toString()],
        },
      for (final item in furniture)
        if (item['collection_request_id'] == null &&
            !collectionFurnitureIds.contains(item['furniture_id'].toString()))
          {
            ...item,
            'request_kind': 'assessment',
            'furniture_title':
                item['title'] ?? item['category_name'] ?? 'Furniture Item',
          },
    ];

    requests.sort((a, b) {
      final first = DateTime.tryParse(
        (a['updated_at'] ?? a['created_at'] ?? '').toString(),
      );

      final second = DateTime.tryParse(
        (b['updated_at'] ?? b['created_at'] ?? '').toString(),
      );

      return (second ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
        first ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
    });

    return requests;
  }

  @override
  void initState() {
    super.initState();
    _requests = loadAllRequests();

    if (widget.initialFurnitureId != null ||
        widget.initialCollectionId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          openInitialRequest();
        }
      });
    }
  }

  Future<void> openInitialRequest() async {
    final userId = FirebaseAuth.instance.currentUser?.uid;

    if (userId == null) return;

    try {
      final requests = await _requests;

      if (!mounted || FirebaseAuth.instance.currentUser?.uid != userId) {
        return;
      }

      Map<String, dynamic>? selected;

      for (final request in requests) {
        final collectionId = int.tryParse(
          request['request_id']?.toString() ?? '',
        );

        final furnitureId = int.tryParse(
          request['furniture_id']?.toString() ?? '',
        );

        if (widget.initialCollectionId != null) {
          if (request['request_kind'] == 'collection' &&
              collectionId == widget.initialCollectionId) {
            selected = request;
            break;
          }
        } else if (widget.initialFurnitureId != null &&
            furnitureId == widget.initialFurnitureId) {
          selected = request;
          break;
        }
      }

      if (selected == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This request is no longer available.')),
        );
        return;
      }

      if (selected['request_kind'] == 'assessment') {
        await openAssessmentDetails(selected);
        return;
      }

      final id = int.tryParse(selected['request_id']?.toString() ?? '');

      if (id == null || id <= 0) {
        throw StateError('Invalid collection reference.');
      }

      final details = await CollectionService.getRequest(id);

      if (!mounted || FirebaseAuth.instance.currentUser?.uid != userId) {
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CollectionDetailsScreen(
            requestId: id.toString(),
            request: {
              ...?selected,
              ...details,
              'furniture_assessment': selected?['furniture_assessment'],
            },
          ),
        ),
      );

      if (mounted) {
        refreshRequests();
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open this request. Please try again.'),
        ),
      );
    }
  }

  void refreshRequests() {
    if (!mounted) return;

    setState(() {
      _requests = loadAllRequests();
    });
  }

  static const Color green = Color(0xFF79C9A3);

  static const Color background = Color(0xFFF8FAF9);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);

  // Active collection request statuses.
  static String assessmentStatusLabel(Map<String, dynamic> data) {
    switch (data['assessment_status']?.toString()) {
      case 'awaiting_ai':
        return 'Awaiting Assessment';
      case 'processing':
        return 'Assessment in Progress';
      case 'pending_review':
        return 'Awaiting Assessment Review';
      case 'resubmission_required':
        return 'New Images Required';
      case 'review_approved':
        return 'Assessment Approved';
      case 'assessment_completed':
        return 'Assessment Completed';
      case 'review_cancelled':
        return 'Cancelled';
      default:
        return data['status'] == 'cancelled'
            ? 'Cancelled'
            : 'Assessment Pending';
    }
  }

  static Color assessmentStatusColor(Map<String, dynamic> data) {
    switch (data['assessment_status']?.toString()) {
      case 'review_approved':
      case 'assessment_completed':
        return const Color(0xFF2F855A);
      case 'pending_review':
      case 'resubmission_required':
        return const Color(0xFFB7791F);
      case 'review_cancelled':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF64748B);
    }
  }

  Future<void> openAssessmentDetails(
    Map<String, dynamic> data, {
    bool showReviewPage = true,
  }) async {
    if (showReviewPage && data['assessment_status'] == 'pending_review') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (reviewContext) => AssessmentUnderReviewScreen(
            openedFromRequests: true,
            onViewDetails: () {
              Navigator.of(reviewContext).push(
                MaterialPageRoute<void>(
                  builder: (_) => AssessmentRequestDetailsScreen(request: data),
                ),
              );
            },
          ),
        ),
      );

      if (mounted) {
        refreshRequests();
      }

      return;
    }
    final id = int.tryParse(data['furniture_id'].toString());

    if (id == null || id <= 0) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (detailsContext) => AssessmentRequestDetailsScreen(
          request: data,
          onContinue: () {
            if (data['next_action'] != 'continue_request') {
              return;
            }

            Navigator.of(detailsContext).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => DeliverySelectionScreen(furnitureId: id),
              ),
            );
          },
          onTryAgain: () {
            Navigator.of(detailsContext).pushReplacement(
              MaterialPageRoute<void>(
                builder: (retryContext) => AssessmentRetryScreen(
                  requestedByAdmin:
                      data['assessment_status'] == 'resubmission_required',
                  adminMessage: data['admin_message']?.toString(),
                  onTryAgain: () {
                    Navigator.of(retryContext).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SubmitFurnitureScreen(existingFurnitureId: id),
                      ),
                    );
                  },
                  onBackToRequests: () {
                    Navigator.of(retryContext).pop();
                  },
                ),
              ),
            );
          },
          onResume: () {
            Navigator.of(detailsContext).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => SubmitFurnitureScreen(
                  existingFurnitureId: id,
                  resumeSavedImages: true,
                ),
              ),
            );
          },
        ),
      ),
    );

    if (!mounted) return;

    refreshRequests();
  }

  Widget assessmentCard(Map<String, dynamic> data) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openAssessmentDetails(data),
        child: buildAssessmentCard(data),
      ),
    );
  }

  Widget buildAssessmentCard(Map<String, dynamic> data) {
    final color = assessmentStatusColor(data);
    final status = assessmentStatusLabel(data);

    final assessmentStatus = data['assessment_status']?.toString();

    final confirmed = [
      'review_approved',
      'assessment_completed',
    ].contains(assessmentStatus);

    final category = data['category_name']?.toString().trim();

    final title = confirmed && category != null && category.isNotEmpty
        ? category
        : assessmentStatusLabel(data);

    final date = DateTime.tryParse(data['created_at']?.toString() ?? '')
        ?.toLocal();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: .45), width: 1.5),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  confirmed
                      ? Icons.chair_outlined
                      : Icons.pending_actions_outlined,
                  color: color,
                  size: 25,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.toString(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: darkText,
                      ),
                    ),

                    if (date != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${date.day}/${date.month}/${date.year}',
                        style: const TextStyle(color: grayText, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          widget.historyOnly == true
              ? 'Request History'
              : widget.historyOnly == false
              ? 'Active Requests'
              : 'My Requests',
          style: const TextStyle(color: darkText, fontWeight: FontWeight.bold),
        ),
      ),
      body: user == null
          ? const Center(child: Text('Please sign in first.'))
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: _requests,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load your requests.'),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: green),
                  );
                }

                final requests = snapshot.data!
                    .where((request) {
                      final finished = isFinished(request);

                      if (widget.historyOnly == true && !finished) {
                        return false;
                      }

                      if (widget.historyOnly == false && finished) {
                        return false;
                      }

                      return selectedFilter == 'All' ||
                          filterGroup(request) == selectedFilter;
                    })
                    .map((request) {
                      final date = DateTime.tryParse(
                        request['created_at']?.toString() ?? '',
                      );

                      return <String, dynamic>{
                        ...request,
                        'itemName':
                            request['furniture_title'] ?? 'Furniture Item',
                        'collectionMethod': request['collection_method'],
                        'assessmentStatus': request['ai_condition'] != null
                            ? 'Completed'
                            : 'awaiting_ai',
                        'createdAt': date == null
                            ? null
                            : Timestamp.fromDate(date),
                      };
                    })
                    .toList();

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        buildFilters(),

                        const SizedBox(height: 20),

                        if (requests.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  widget.historyOnly == true
                                      ? Icons.history_rounded
                                      : Icons.pending_actions_outlined,
                                  color: grayText,
                                  size: 48,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  selectedFilter != 'All'
                                      ? 'No matching requests'
                                      : widget.historyOnly == true
                                      ? 'No past requests'
                                      : 'No active requests',
                                  style: const TextStyle(
                                    color: darkText,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  selectedFilter != 'All'
                                      ? 'No requests match this filter.'
                                      : widget.historyOnly == true
                                      ? 'Your finished requests will appear here.'
                                      : 'Track your ongoing furniture requests.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: grayText,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        ...requests.map(
                          (request) => request['request_kind'] == 'assessment'
                              ? assessmentCard(request)
                              : _requestCard(
                                  context,
                                  request['request_id'].toString(),
                                  request,
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _requestCard(
    BuildContext context,
    String id,
    Map<String, dynamic> data,
  ) {
    final status = (data['status'] ?? 'pending').toString().toLowerCase();

    final color = _statusColor(status);
    final paleColor = _statusBackground(status);

    final item = data['itemName'] ?? 'Furniture Item';
    final city = data['city'] ?? '';
    final method = data['collectionMethod'] ?? '';

    final metadata = [
      city.toString(),
      method.toString(),
    ].where((value) => value.trim().isNotEmpty).join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    CollectionDetailsScreen(requestId: id, request: data),
              ),
            );

            refreshRequests();
          },
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: color.withValues(alpha: .45),
                width: 1.5,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: paleColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(_statusIcon(status), color: color, size: 25),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.toString(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: darkText,
                        ),
                      ),
                      if (metadata.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          metadata,
                          style: const TextStyle(color: grayText, fontSize: 13),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _statusBadge(status),
                          Text(
                            _statusDescription(status),
                            style: TextStyle(
                              color: color,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: grayText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _statusBadge(String status) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: _statusBackground(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'pending_assessment':
        return 'Awaiting Assessment';
      case 'pending':
        return 'Pending';

      case 'accepted':
        return 'Accepted';

      case 'scheduled':
        return 'Scheduled';

      case 'verified':
        return 'Verified';

      case 'rejected':
      case 'declined':
        return 'Rejected';

      case 'cancelled':
        return 'Cancelled';
      case 'collected':
        return 'Collected';

      default:
        return status.replaceAll('_', ' ');
    }
  }

  static String _statusDescription(String status) {
    switch (status) {
      case 'pending_assessment':
        return 'Your item is awaiting assessment';
      case 'pending':
        return 'Waiting for partner review';

      case 'accepted':
        return 'Collection request accepted';

      case 'scheduled':
        return 'Your collection has been scheduled';

      case 'verified':
        return 'Your collection has been verified';

      case 'cancelled':
        return 'Collection request cancelled';

      case 'rejected':
      case 'declined':
        return 'Collection request rejected';

      case 'collected':
        return 'Item collected';

      default:
        return 'View collection details';
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'accepted':
      case 'collected':
        return const Color(0xFF21865A);

      case 'rejected':
      case 'declined':
        return const Color(0xFFD84C4C);

      case 'pending':
        return const Color(0xFFBD820C);

      default:
        return grayText;
    }
  }

  static Color _statusBackground(String status) {
    switch (status) {
      case 'accepted':
      case 'collected':
        return const Color(0xFFE4F7EB);

      case 'rejected':
      case 'declined':
        return const Color(0xFFFFE9E9);

      case 'pending':
        return const Color(0xFFFFF3D6);

      default:
        return const Color(0xFFF1F2F4);
    }
  }

  static IconData _statusIcon(String status) {
    switch (status) {
      case 'accepted':
      case 'collected':
        return Icons.check_circle_outline_rounded;

      case 'rejected':
      case 'declined':
        return Icons.cancel_outlined;

      case 'pending':
        return Icons.schedule_rounded;

      default:
        return Icons.inventory_2_outlined;
    }
  }
}

class CollectionDetailsScreen extends StatefulWidget {
  final String requestId;
  final Map<String, dynamic> request;

  const CollectionDetailsScreen({
    super.key,
    required this.requestId,
    required this.request,
  });

  @override
  State<CollectionDetailsScreen> createState() =>
      _CollectionDetailsScreenState();
}

class _CollectionDetailsScreenState extends State<CollectionDetailsScreen> {
  String get requestId => widget.requestId;

  late Map<String, dynamic> request;

  bool _cancelling = false;

  String get collectionPartner {
    final name = request['partner_name']?.toString().trim();

    if (name != null && name.isNotEmpty) {
      return name;
    }

    final status = request['status']?.toString().toLowerCase();

    if (['cancelled', 'rejected', 'declined'].contains(status)) {
      return 'No partner assigned';
    }

    if (status == 'pending') {
      return 'Awaiting partner assignment';
    }

    return 'Not available';
  }

  String get collectionReward {
    final status = request['status']?.toString().toLowerCase();

    if (['cancelled', 'rejected', 'declined'].contains(status)) {
      return 'No points awarded';
    }

    if (['verified', 'completed'].contains(status)) {
      final points = int.tryParse(request['awarded_points']?.toString() ?? '');

      if (points != null && points > 0) {
        return '$points points earned';
      }

      return 'Reward information unavailable';
    }

    if (status == 'collected') {
      return 'Awaiting verification';
    }

    return 'Pending collection and verification';
  }

  String _scheduledDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();

    if (date == null) return 'Not available';

    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return '${date.day}/${date.month}/${date.year} at $hour:$minute';
  }

  Map<String, dynamic>? get furnitureAssessment {
    final value = request['furniture_assessment'];

    if (value is! Map) return null;

    final assessment = Map<String, dynamic>.from(value);

    if (assessment['furniture_id'] == null ||
        assessment['furniture_id'].toString() !=
            request['furniture_id']?.toString()) {
      return null;
    }

    return assessment;
  }

  Future<void> viewFurnitureAssessment() async {
    final assessment = furnitureAssessment;

    if (assessment == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AssessmentRequestDetailsScreen(request: assessment),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    request = Map<String, dynamic>.from(widget.request);
  }

  bool get canCancel {
    final id = int.tryParse(requestId);
    final status = request['status']?.toString().toLowerCase();

    return id != null &&
        id > 0 &&
        request['request_id']?.toString() == requestId &&
        ['pending', 'accepted', 'scheduled'].contains(status) &&
        request['collected_at'] == null &&
        request['verified_at'] == null &&
        request['verified_by'] == null;
  }

  Future<void> cancelCollection() async {
    if (_cancelling || !canCancel) return;

    String reason = '';

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, updateDialog) {
            return AlertDialog(
              title: const Text('Cancel Collection Request'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Are you sure you want to cancel this request? '
                    'No reward points will be awarded.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    maxLength: 500,
                    maxLines: 3,
                    onChanged: (value) {
                      updateDialog(() {
                        reason = value.trim();
                      });
                    },
                    decoration: const InputDecoration(
                      labelText: 'Cancellation reason',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Keep Request'),
                ),
                TextButton(
                  onPressed: reason.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                  child: const Text('Confirm Cancellation'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted || _cancelling) return;

    setState(() => _cancelling = true);

    try {
      await CollectionService.cancelRequest(int.parse(requestId), reason);

      if (!mounted) return;

      setState(() {
        request = {
          ...request,
          'status': 'cancelled',
          'cancellation_reason': reason,
        };
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Collection request cancelled successfully.'),
        ),
      );

      try {
        final updated = await CollectionService.getRequest(
          int.parse(requestId),
        );

        if (!mounted) return;

        setState(() {
          request = {
            ...request,
            ...updated,
            'furniture_assessment': request['furniture_assessment'],
          };
        });
      } catch (_) {
        // Cancellation succeeded; retain the updated local status.
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not cancel request: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
      }
    }
  }

  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFF8FAF9);

  String _date(dynamic value) {
    final DateTime? date;

    if (value is Timestamp) {
      date = value.toDate();
    } else if (value is DateTime) {
      date = value.toLocal();
    } else {
      date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    }

    if (date == null) return 'Not available';

    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final status = (request['status'] ?? 'pending').toString().toLowerCase();

    final color = _CollectionRequestsScreenState._statusColor(status);

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Collection Details'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: _CollectionRequestsScreenState._statusBackground(
                      status,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        _CollectionRequestsScreenState._statusIcon(status),
                        color: color,
                        size: 52,
                      ),

                      const SizedBox(height: 12),

                      Text(
                        _CollectionRequestsScreenState._statusLabel(status),
                        style: TextStyle(
                          color: color,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        _CollectionRequestsScreenState._statusDescription(
                          status,
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: color),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                if (furnitureAssessment != null) ...[
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: viewFurnitureAssessment,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDEF2E8),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.fact_check_outlined,
                                color: Color(0xFF2F6B52),
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Furniture Assessment',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'View submitted images and AI results',
                                    style: TextStyle(
                                      color: grayText,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: grayText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],

                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Request Information',
                        style: TextStyle(
                          color: darkText,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 22),

                      _detail(
                        'Item',
                        CollectionRequestsScreen.requestTitle(request),
                      ),

                      _detail(
                        'Collection Method',
                        request['collection_method'] ??
                            request['collectionMethod'] ??
                            '',
                      ),

                      _detail(
                        'AI Assessment',
                        request['ai_condition'] != null
                            ? 'Completed'
                            : request['assessmentStatus'] == 'awaiting_ai'
                            ? 'Not completed yet'
                            : (request['assessmentStatus'] ??
                                  'Not completed yet'),
                      ),

                      _detail(
                        'Submitted',
                        _date(request['created_at'] ?? request['createdAt']),
                      ),

                      _detail('Collection Partner', collectionPartner),

                      _detail('Reward Points', collectionReward),

                      const Divider(height: 30),

                      const Text(
                        'Pickup Address',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: darkText,
                        ),
                      ),

                      const SizedBox(height: 18),

                      _detail('City', request['city'] ?? ''),

                      _detail('District', request['district'] ?? ''),

                      _detail('Street', request['street'] ?? ''),

                      _detail('Building', request['building'] ?? ''),

                      if ((request['instructions'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                        _detail('Pickup Instructions', request['instructions']),

                      const Divider(height: 30),

                      if (request['scheduled_at'] != null)
                        _detail(
                          'Scheduled Collection',
                          _scheduledDate(request['scheduled_at']),
                        ),

                      if (request['collected_at'] != null)
                        _detail('Collected On', _date(request['collected_at'])),

                      if (request['verified_at'] != null)
                        _detail('Verified On', _date(request['verified_at'])),

                      if ((request['cancellation_reason'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                        _detail(
                          'Cancellation Reason',
                          request['cancellation_reason'],
                        ),

                      if ((request['rejection_reason'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                        _detail(
                          'Rejection Reason',
                          request['rejection_reason'],
                        ),

                      if (request['cancelled_at'] != null)
                        _detail('Cancelled On', _date(request['cancelled_at'])),

                      _detail('Request ID', requestId),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                if (canCancel) ...[
                  OutlinedButton.icon(
                    onPressed: _cancelling ? null : cancelCollection,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.all(16),
                      side: const BorderSide(color: Colors.red),
                    ),
                    icon: _cancelling
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cancel_outlined),
                    label: Text(
                      _cancelling
                          ? 'Cancelling...'
                          : 'Cancel Collection Request',
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detail(String title, dynamic value) {
    final text = value?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: grayText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 5),

          SelectableText(
            text.isEmpty ? 'Not available' : text,
            style: const TextStyle(color: darkText, fontSize: 15),
          ),
        ],
      ),
    );
  }
}
