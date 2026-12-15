import '../core/widgets/backend_points.dart';
import '../core/widgets/backend_user_name.dart';
import '../core/layout/responsive_layout.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/services/api_service.dart';

import 'address_editor.dart';
import 'submit_furniture_screen.dart';
import 'rewards_screen.dart';
import 'profile_screen.dart';
import 'login_screen.dart';
import 'collection_requests_screen.dart';
import 'notifications_screen.dart';
import '../core/services/notification_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _streamUid;

  late Stream<Map<String, dynamic>> _accountStream;
  late Stream<Map<String, dynamic>?> _addressStream;
  late Stream<List<Map<String, dynamic>>> _submissionsStream;
  late Stream<List<Map<String, dynamic>>> _notificationsStream;

  void _prepareStreams(String uid) {
    if (_streamUid == uid) return;

    _streamUid = uid;

    _accountStream = backendUpdates(uid, loadAccount);
    _addressStream = backendUpdates(uid, loadAddress);

    _submissionsStream = backendUpdates(
      uid,
      CollectionRequestsScreen.loadRequests,
    ).asBroadcastStream(onCancel: (subscription) => subscription.cancel());

    _notificationsStream = notificationUpdates(uid)
        .asBroadcastStream(onCancel: (subscription) => subscription.cancel());
  }

  static Stream<T> backendUpdates<T>(
    String uid,
    Future<T> Function() load,
  ) async* {
    while (FirebaseAuth.instance.currentUser?.uid == uid) {
      try {
        final result = await load();

        if (FirebaseAuth.instance.currentUser?.uid != uid) return;

        yield result;
      } catch (error, stackTrace) {
        if (FirebaseAuth.instance.currentUser?.uid != uid) return;

        yield* Stream<T>.error(error, stackTrace);
      }

      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  static Future<Map<String, dynamic>> loadAccount() async {
    final response = await ApiService.get('/users/me');

    if (response is! Map) {
      throw const ApiException('Invalid account response.');
    }

    return Map<String, dynamic>.from(response);
  }

  static Future<Map<String, dynamic>?> loadAddress() async {
    final response = await ApiService.get('/addresses');

    if (response is! List) {
      throw const ApiException('Invalid address response.');
    }

    if (response.isEmpty) return null;

    return Map<String, dynamic>.from(response.first as Map);
  }

  static int dateOrder(dynamic value) {
    return DateTime.tryParse(value?.toString() ?? '')?.millisecondsSinceEpoch ??
        0;
  }

  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);
  static const Color background = Color(0xFFF8FAF9);
  static const Color borderColor = Color(0xFFE5E7EB);

  void openSubmitFurniture(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SubmitFurnitureScreen()),
    );
  }

  void openRewards(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const RewardsScreen()),
    );
  }

  void openProfile(BuildContext context) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  Future<void> markCollectionUpdatesRead() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final notifications = await NotificationService.getNotifications(
        status: 'unread',
      );

      for (final notification in notifications) {
        if (FirebaseAuth.instance.currentUser?.uid != user.uid) return;

        if (notification['collection_request_id'] != null) {
          final id = int.tryParse(notification['notification_id'].toString());

          if (id != null) {
            await NotificationService.markAsRead(id);
          }
        }
      }
    } catch (error) {
      debugPrint('Could not mark collection updates as read: $error');
    }
  }

  Future<void> openCollections(BuildContext context) async {
    markCollectionUpdatesRead();

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CollectionRequestsScreen(historyOnly: false),
      ),
    );
  }

  Future<void> openAllItems(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CollectionRequestsScreen(historyOnly: true),
      ),
    );
  }

  Future<void> openNotifications(BuildContext context) async {
    await NotificationsScreen.show(context);
    if (!context.mounted) return;
    // Retained polling streams update the screen automatically.
  }

  Future<void> goToLogin(BuildContext context) async {
    await FirebaseAuth.instance.signOut();

    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  String formatPoints(int points) {
    return points.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
  }

  String formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();

    if (date == null) return 'Date unavailable';

    return '${date.day}/${date.month}/${date.year}';
  }

  Color statusColor(String status) {
    switch (status.toLowerCase()) {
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

  Color statusBackground(String status) {
    switch (status.toLowerCase()) {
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

  String statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'Pending';
      case 'scheduled':
        return 'Scheduled';
      case 'verified':
        return 'Verified';
      case 'cancelled':
        return 'Cancelled';

      case 'accepted':
        return 'Accepted';

      case 'rejected':
      case 'declined':
        return 'Rejected';

      case 'collected':
        return 'Collected';

      default:
        return status.replaceAll('_', ' ');
    }
  }

  IconData statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return Icons.check_circle_outline_rounded;

      case 'collected':
        return Icons.inventory_2_outlined;

      case 'rejected':
      case 'declined':
        return Icons.cancel_outlined;

      case 'pending':
        return Icons.local_shipping_outlined;

      default:
        return Icons.inventory_2_outlined;
    }
  }

  Widget submissionCard(BuildContext context, Map<String, dynamic> data) {
    final itemName = CollectionRequestsScreen.requestTitle(data);

    final displayStatus = CollectionRequestsScreen.requestStatus(data);

    final city = data['city']?.toString() ?? '';
    final group = CollectionRequestsScreen.requestGroup(data);

    final status = group == 'Assessment' ? 'pending' : group.toLowerCase();
    final color = statusColor(status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () async {
            final isAssessment = data['request_kind'] == 'assessment';

            final furnitureId = int.tryParse(
              data['furniture_id']?.toString() ?? '',
            );

            final collectionId = int.tryParse(
              data['request_id']?.toString() ?? '',
            );

            if (isAssessment) {
              if (furnitureId == null || furnitureId <= 0) return;
            } else {
              if (collectionId == null || collectionId <= 0) return;
            }

            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CollectionRequestsScreen(
                  historyOnly: CollectionRequestsScreen.isFinished(data),
                  initialFurnitureId: isAssessment ? furnitureId : null,
                  initialCollectionId: isAssessment ? null : collectionId,
                ),
              ),
            );
          },
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: color.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: statusBackground(status),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(statusIcon(status), color: color, size: 29),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        itemName,
                        style: const TextStyle(
                          color: darkText,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 7),

                      Text(
                        city.isEmpty
                            ? formatDate(data['created_at'])
                            : '$city • ${formatDate(data['created_at'])}',
                        style: const TextStyle(color: grayText, fontSize: 12),
                      ),

                      const SizedBox(height: 8),

                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusBackground(status),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            displayStatus,
                            style: TextStyle(
                              color: color,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF9CA3AF),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget emptyCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4DE),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: const Color(0xFFE2A33B), size: 29),
          ),

          const SizedBox(width: 15),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: darkText,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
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

          const Icon(Icons.chevron_right_rounded, color: Color(0xFF9CA3AF)),
        ],
      ),
    );
  }

  Widget requestsSection(
    BuildContext context,
    Stream<List<Map<String, dynamic>>> stream, {
    required bool isCollectionRequests,
  }) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return emptyCard(
            icon: Icons.error_outline,
            title: isCollectionRequests
                ? 'Could not load active requests'
                : 'Could not load request history',
            description: 'Please check your connection and try again.',
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(color: green),
            ),
          );
        }

        final allDocuments = snapshot.data!.toList();

        final documents = allDocuments.where((document) {
          final finished = CollectionRequestsScreen.isFinished(document);

          return isCollectionRequests ? !finished : finished;
        }).toList();

        documents.sort((a, b) {
          return dateOrder(b['created_at'])
              .compareTo(dateOrder(a['created_at']));
        });
        if (documents.isEmpty) {
          return InkWell(
            onTap: () {
              if (isCollectionRequests) {
                openCollections(context);
              } else {
                openAllItems(context);
              }
            },
            borderRadius: BorderRadius.circular(20),
            child: emptyCard(
              icon: isCollectionRequests
                  ? Icons.local_shipping_outlined
                  : Icons.chair_outlined,
              title: isCollectionRequests
                  ? 'No active requests'
                  : 'No past requests',
              description: isCollectionRequests
                  ? 'Track your ongoing furniture requests.'
                  : 'Your finished requests will appear here.',
            ),
          );
        }

        return Column(
          children: documents
              .take(isCollectionRequests ? 3 : 2)
              .map((document) => submissionCard(context, document))
              .toList(),
        );
      },
    );
  }

  Stream<List<Map<String, dynamic>>> notificationUpdates(String uid) async* {
    while (FirebaseAuth.instance.currentUser?.uid == uid) {
      try {
        final notifications = await NotificationService.getNotifications(
          status: 'unread',
        );

        if (FirebaseAuth.instance.currentUser?.uid != uid) return;

        yield notifications;
      } catch (error) {
        debugPrint('Could not load notifications: $error');
      }

      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  Widget collectionUnreadBadge() {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _notificationsStream,
      builder: (context, snapshot) {
        final count =
            snapshot.data
                ?.where(
                  (notification) =>
                      notification['collection_request_id'] != null,
                )
                .length ??
            0;
        if (count == 0) {
          return const SizedBox.shrink();
        }

        return Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: darkGreen,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      },
    );
  }

  Widget sectionHeader(
    BuildContext context,
    String title, {
    required bool isCollectionRequests,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: darkText,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),

        if (isCollectionRequests) collectionUnreadBadge(),
        TextButton(
          onPressed: () {
            if (isCollectionRequests) {
              openCollections(context);
            } else {
              openAllItems(context);
            }
          },
          child: const Text(
            'View All',
            style: TextStyle(color: darkGreen, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        backgroundColor: background,
        body: Center(
          child: ElevatedButton(
            onPressed: () => goToLogin(context),
            child: const Text('Go to Login'),
          ),
        ),
      );
    }

    _prepareStreams(user.uid);

    final submissionsStream = _submissionsStream;

    return StreamBuilder<Map<String, dynamic>>(
      stream: _accountStream,
      builder: (context, userSnapshot) {
        if (userSnapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Text('Could not load your account: ${userSnapshot.error}'),
            ),
          );
        }

        if (!userSnapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: green)),
          );
        }

        final userData = userSnapshot.data!;

        if (userData['role'] != 'user' || userData['is_active'] != true) {
          return Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => goToLogin(context),
                child: const Text('Back to Login'),
              ),
            ),
          );
        }

        final storedName = (userData['full_name'] as String?)?.trim() ?? '';

        final name = storedName.isEmpty ? 'User' : storedName;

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
                        selected: true,
                        onTap: () {},
                      ),

                      _navItem(
                        icon: Icons.card_giftcard_rounded,
                        text: 'Rewards',
                        onTap: () => openRewards(context),
                      ),

                      _navItem(
                        icon: Icons.person_outline_rounded,
                        text: 'Profile',
                        onTap: () => openProfile(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          backgroundColor: background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 35),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // HEADER
                            Row(
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: green.withValues(alpha: 0.18),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.person_rounded,
                                    color: darkGreen,
                                    size: 30,
                                  ),
                                ),

                                const SizedBox(width: 14),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      BackendUserName(
                                        key: ValueKey(name),
                                        prefix: 'Welcome back, ',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: darkText,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),

                                      const SizedBox(height: 5),

                                      // SAVED ADDRESS
                                      StreamBuilder<Map<String, dynamic>?>(
                                        stream: _addressStream,
                                        builder: (context, addressSnapshot) {
                                          final address = addressSnapshot.data;

                                          final city =
                                              (address?['city'] as String?)
                                                  ?.trim() ??
                                              '';

                                          final district =
                                              (address?['district'] as String?)
                                                  ?.trim() ??
                                              '';

                                          String label;

                                          if (addressSnapshot.hasError) {
                                            label = 'Location unavailable';
                                          } else if (city.isEmpty) {
                                            label = 'Add your location';
                                          } else if (district.isEmpty) {
                                            label = '$city, Saudi Arabia';
                                          } else {
                                            label = '$district, $city';
                                          }

                                          return InkWell(
                                            onTap: () {
                                              AddressEditor.show(
                                                context,
                                                user.uid,
                                              );
                                            },
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 4,
                                                  ),
                                              child: Row(
                                                children: [
                                                  const Icon(
                                                    Icons.location_on_outlined,
                                                    size: 16,
                                                    color: grayText,
                                                  ),

                                                  const SizedBox(width: 4),

                                                  Flexible(
                                                    child: Text(
                                                      label,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: grayText,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),

                                                  const SizedBox(width: 4),

                                                  const Icon(
                                                    Icons.edit_outlined,
                                                    size: 13,
                                                    color: grayText,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),

                                // NOTIFICATION BELL
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: StreamBuilder<List<Map<String, dynamic>>>(
                                    stream: _notificationsStream,
                                    builder: (context, snapshot) {
                                      final unreadCount =
                                          snapshot.data?.length ?? 0;
                                      return Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          IconButton(
                                            tooltip: 'Notifications',
                                            onPressed: () =>
                                                openNotifications(context),
                                            icon: const Icon(
                                              Icons.notifications_none_rounded,
                                              color: darkText,
                                            ),
                                          ),

                                          if (unreadCount > 0)
                                            Positioned(
                                              top: 2,
                                              right: 2,
                                              child: Container(
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 17,
                                                      minHeight: 17,
                                                    ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 3,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFD84C4C,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                ),
                                                alignment: Alignment.center,
                                                child: Text(
                                                  unreadCount > 99
                                                      ? '99+'
                                                      : '$unreadCount',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 30),

                            ResponsiveSections(
                              leftSections: const [0, 2],
                              sections: [
                                [
                                  // POINTS CARD
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Color(0xFF78C9A3),
                                          Color(0xFF5CAF82),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(26),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x242F6B52),
                                          blurRadius: 20,
                                          offset: Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          children: [
                                            Container(
                                              width: 46,
                                              height: 46,
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.20,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              child: const Icon(
                                                Icons.stars_rounded,
                                                color: Colors.white,
                                                size: 27,
                                              ),
                                            ),

                                            const SizedBox(width: 13),

                                            const Text(
                                              'Collected Points',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),

                                        const SizedBox(height: 22),

                                        BackendPoints(
                                          builder: (points) => Text(
                                            points,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 42,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),

                                        const SizedBox(height: 5),

                                        const Text(
                                          'points available',
                                          style: TextStyle(
                                            color: Color(0xFFEAF8F1),
                                            fontSize: 14,
                                          ),
                                        ),

                                        const SizedBox(height: 22),

                                        SizedBox(
                                          height: 46,
                                          child: ElevatedButton(
                                            onPressed: () =>
                                                openRewards(context),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.white,
                                              foregroundColor: darkGreen,
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                            ),
                                            child: const Wrap(
                                              children: [
                                                Text(
                                                  'View Rewards',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                SizedBox(width: 5),
                                                Icon(
                                                  Icons.chevron_right_rounded,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  const SizedBox(height: 28),
                                ],
                                [
                                  // ACTIVE COLLECTION REQUESTS ONLY
                                  sectionHeader(
                                    context,
                                    'Active Requests',
                                    isCollectionRequests: true,
                                  ),

                                  const SizedBox(height: 14),

                                  requestsSection(
                                    context,
                                    submissionsStream,
                                    isCollectionRequests: true,
                                  ),

                                  const SizedBox(height: 28),
                                ],
                                [
                                  // SUBMIT FURNITURE
                                  const Text(
                                    'Ready to make an impact?',
                                    style: TextStyle(
                                      color: darkText,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),

                                  const SizedBox(height: 14),

                                  SizedBox(
                                    width: double.infinity,
                                    height: 64,
                                    child: ElevatedButton(
                                      onPressed: () =>
                                          openSubmitFurniture(context),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: green,
                                        foregroundColor: Colors.white,
                                        elevation: 2,
                                        shadowColor: const Color(0x332F6B52),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                        ),
                                      ),
                                      child: const Wrap(
                                        alignment: WrapAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.add_circle_outline_rounded,
                                            size: 25,
                                          ),
                                          SizedBox(width: 10),
                                          Text(
                                            'Submit Furniture',
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  const SizedBox(height: 30),
                                ],
                                [
                                  // ALL ITEMS INCLUDING HISTORY
                                  sectionHeader(
                                    context,
                                    'Request History',
                                    isCollectionRequests: false,
                                  ),

                                  const SizedBox(height: 14),

                                  requestsSection(
                                    context,
                                    submissionsStream,
                                    isCollectionRequests: false,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // BOTTOM NAVIGATION
                  ],
                ),
              ),
            ),
          ),
        );
      },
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

// COMPLETE HISTORY SCREEN FOR "YOUR ITEMS"
class AllItemsScreen extends StatelessWidget {
  const AllItemsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CollectionRequestsScreen(historyOnly: true);
  }
}
