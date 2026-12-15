import 'dart:typed_data';

import 'admin_assessment_reviews_page.dart';
import 'admin_vouchers_page.dart';
import '../core/services/assessment_service.dart';

import '../core/services/notification_service.dart';
import '../core/services/api_service.dart';
import '../core/layout/app_toast.dart';

import 'package:flutter/rendering.dart';

import 'dart:async';

import '../core/layout/responsive_layout.dart';
import '../core/layout/notification_dialog.dart';
import '../core/layout/portal_drawer.dart';
import 'login_screen.dart';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final db = FirebaseFirestore.instance;
  final auth = FirebaseAuth.instance;

  static const dark = Color(0xFF1F2937);
  static const background = Color(0xFFF8FAFC);
  static const green = Color(0xFF10B981);
  static const red = Color(0xFFEF4444);
  static const orange = Color(0xFFF59E0B);
  static const blue = Color(0xFF0EA5E9);

  final _portalScaffold = GlobalKey<ScaffoldState>();
  int selectedIndex = 0;
  int? _assessmentNotificationReviewId;
  int _assessmentNavigationVersion = 0;
  String _partnerFilter = 'all';

  final _partnerSearch = TextEditingController();
  final _userSearch = TextEditingController();

  bool matchesSearch(String query, List<dynamic> values) {
    final text = query.trim().toLowerCase();

    return text.isEmpty ||
        values.any((v) => (v?.toString() ?? '').toLowerCase().contains(text));
  }

  Widget adminSearch(TextEditingController controller, String hint) {
    return TextField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  controller.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF374151), width: 1.5),
        ),
      ),
    );
  }

  void openOverviewPage(int index, {String filter = 'all'}) {
    setState(() {
      selectedIndex = index;
      _partnerFilter = filter;
    });
  }

  bool processing = false;

  final titles = const [
    'Overview',
    'Partner Applications',
    'Users',
    'Submissions',
    'Collections',

    'Support Requests',
    'Profile Change Requests',
    'Assessment Reviews',
    'Reward Verification',
    'Voucher Management',
  ];

  final icons = const [
    Icons.dashboard_outlined,
    Icons.business_center_outlined,
    Icons.people_outline,
    Icons.inventory_2_outlined,
    Icons.local_shipping_outlined,

    Icons.support_agent_outlined,
    Icons.edit_document,
    Icons.fact_check_outlined,
    Icons.stars_outlined,
    Icons.confirmation_number_outlined,
  ];

  final _subscriptions = <StreamSubscription>[];

  final _latest = <String, QuerySnapshot<Map<String, dynamic>>>{};

  final _errors = <String, Object>{};

  final _liveUpdates = ValueNotifier<int>(0);

  List<Map<String, dynamic>>? _activityCache;

  @override
  void initState() {
    super.initState();

    _refreshAdminNotificationCount();
    _refreshPostgresSidebar();

    _adminNotificationTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      _refreshAdminNotificationCount();
    });

    _adminSidebarTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      _refreshPostgresSidebar();
    });
  }

  AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> cachedSnapshot(
    String key,
  ) {
    final failure = _errors[key];

    if (failure != null) {
      return AsyncSnapshot.withError(ConnectionState.active, failure);
    }

    final data = _latest[key];

    if (data == null) {
      return const AsyncSnapshot.waiting();
    }

    return AsyncSnapshot.withData(ConnectionState.active, data);
  }

  Widget cachedBuilder({
    required String collection,
    required Widget Function(
      BuildContext,
      AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>,
    )
    builder,
  }) {
    return Builder(
      builder: (context) => builder(context, cachedSnapshot(collection)),
    );
  }

  @override
  void dispose() {
    _partnerSearch.dispose();
    _userSearch.dispose();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }

    _adminNotificationTimer?.cancel();
    _adminSidebarTimer?.cancel();
    _liveUpdates.dispose();

    super.dispose();
  }

  final Map<int, int> _postgresSidebarCounts = {};
  bool _sidebarLoading = false;

  Future<void> _refreshPostgresSidebar() async {
    if (_sidebarLoading || !mounted) return;

    _sidebarLoading = true;

    try {
      final results = await Future.wait([
        ApiService.get('/admin/partners'),
        ApiService.get('/admin-collections?status=all'),
        ApiService.get('/admin-support?status=all'),
        ApiService.get('/admin/change-requests'),
        AssessmentService.getPendingCount().catchError((Object e) {
          debugPrint('Assessment count refresh failed: $e');
          return _postgresSidebarCounts[7] ?? 0;
        }),
      ]);

      final applications = results[0]['applications'] as List;
      final collections = results[1] as List;
      final support = results[2] as List;
      final changes = results[3]['change_requests'] as List;

      final counts = <int, int>{
        1: applications
            .where((d) => d['application_status'] == 'pending')
            .length,
        4: collections.where((d) => d['status'] == 'collected').length,
        5: support
            .where((d) => ['pending', 'in_progress'].contains(d['status']))
            .length,
        6: changes.where((d) => d['status'] == 'pending').length,
        7: results[4] as int,
        8: collections.where((d) => d['status'] == 'collected').length,
      };

      if (!mounted) return;

      final changed = counts.entries.any(
        (entry) => _postgresSidebarCounts[entry.key] != entry.value,
      );

      if (changed) {
        setState(() {
          _postgresSidebarCounts
            ..clear()
            ..addAll(counts);
        });
      }
    } catch (e) {
      debugPrint('Admin sidebar refresh failed: $e');
    } finally {
      _sidebarLoading = false;
    }
  }

  int attentionCount(int index) {
    return _postgresSidebarCounts[index] ?? 0;
  }

  final Set<String> _readActivity = {};

  String _noticeKey(Map<String, dynamic> notice) {
    return [notice['id'], notice['title'], notice['when']].join('|');
  }

  List<Map<String, dynamic>> _cachedActivity() =>
      _activityCache ??= _calculateActivity();

  List<Map<String, dynamic>> _calculateActivity() {
    const keys = ['applications', 'users', 'submissions', 'support', 'changes'];

    if (keys.any((key) => !_latest.containsKey(key))) {
      return [];
    }

    return _activityItems(
      _latest['applications']!,
      _latest['users']!,
      _latest['submissions']!,
      _latest['support']!,
      _latest['changes']!,
    );
  }

  List<Map<String, dynamic>> importantNotices(
    List<Map<String, dynamic>> notices,
  ) {
    return notices
        .where((notice) {
          final page = notice['page'];
          final title = notice['title'].toString().toLowerCase();

          return (page == 1 && title == 'new partner application') ||
              (page == 5 &&
                  (title.endsWith('open') || title.endsWith('in progress')));
        })
        .take(40)
        .toList();
  }

  int get unreadCount =>
      importantNotices(_cachedActivity())
          .where((notice) => !_readActivity.contains(_noticeKey(notice)))
          .length;

  Widget notificationIcon() {
    final count = _adminNotificationCount;

    return Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      backgroundColor: red,
      child: const Icon(Icons.notifications_outlined, color: dark),
    );
  }

  Widget sidebarCounter(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: blue,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  String value(dynamic v, [String fallback = 'Not provided']) {
    if (v == null || v.toString().trim().isEmpty) {
      return fallback;
    }
    return v.toString();
  }

  String date(dynamic v) {
    if (v is Timestamp) {
      return v.toDate().toLocal().toString().split('.').first;
    }
    return 'Not available';
  }

  String label(String s) => s.replaceAll('_', ' ').toUpperCase();

  Color statusColor(String status) {
    switch (status) {
      case 'approved':
      case 'resolved':
      case 'collected':
        return green;
      case 'rejected':
      case 'declined':
      case 'cancelled':
        return red;
      case 'in_progress':
      case 'accepted':
      case 'scheduled':
        return blue;
      default:
        return orange;
    }
  }

  void message(String text) {
    if (!mounted) return;

    _showPortalToast(context, SnackBar(content: Text(text)));
  }

  Future<void> requireAdmin() async {
    final user = auth.currentUser;

    if (user == null) {
      throw Exception('Please sign in.');
    }

    final token = await user.getIdTokenResult(true);

    if (token.claims?['admin'] != true) {
      throw Exception('Administrator permission is required.');
    }
  }

  // ============================================================
  // SHARED UI COMPONENTS
  // ============================================================

  Widget panel(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }

  Widget heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: dark,
        ),
      ),
    );
  }

  Widget info(String title, dynamic data) =>
      ResponsiveDetail(label: title, value: value(data));

  Widget badge(String status) {
    final color = statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label(status),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget empty(String title) {
    return panel(
      Padding(
        padding: const EdgeInsets.all(30),
        child: Center(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      ),
    );
  }

  Widget loading() {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget error(Object? e) {
    return empty('Firebase error: $e');
  }

  Widget stat(
    String title,
    String number,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) {
    return Container(
      width: 245,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onTap,
          mouseCursor: onTap == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(15),
          hoverColor: color.withValues(alpha: 0.06),
          splashColor: color.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: color, size: 27),
                    const Spacer(),
                    if (onTap != null)
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.grey,
                        size: 18,
                      ),
                  ],
                ),
                const SizedBox(height: 15),
                Text(
                  number,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(title, style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget stats(List<Widget> cards) => ResponsiveMetrics(children: cards);

  // ============================================================
  // MAIN DASHBOARD
  // ============================================================

  void selectDestination(int index) {
    if (index == 8) {
      _adminCollectionsFuture = _loadAdminCollections();
    }

    _portalScaffold.currentState?.closeDrawer();

    if (index == 7) {
      setState(() {
        selectedIndex = 7;
        _assessmentNotificationReviewId = null;
        _assessmentNavigationVersion++;
        _partnerFilter = 'all';
      });
      return;
    }

    if (selectedIndex != index) {
      setState(() {
        selectedIndex = index;
        _partnerFilter = 'all';
      });
    }
  }

  Future<void> signOutFromDrawer() async {
    _portalScaffold.currentState?.closeDrawer();
    try {
      await auth.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      }
    } catch (_) {
      message('Could not sign out. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 1050;
      if (wide && (_portalScaffold.currentState?.isDrawerOpen ?? false)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _portalScaffold.currentState?.closeDrawer();
        });
      }

      return Scaffold(
        key: _portalScaffold,
        backgroundColor: background,
        drawerEnableOpenDragGesture: !wide,
        drawer: PortalDrawer(
          title: 'Baddel Admin',
          account: auth.currentUser?.email ?? 'Administrator',
          dark: true,
          destinations: [
            for (final i in _destinationOrder)
              PortalDestination(
                attentionCount(i) > 0
                    ? '${titles[i]} (${attentionCount(i)})'
                    : titles[i],
                icons[i],
              ),
          ],
          selectedIndex: _destinationOrder.indexOf(selectedIndex),
          onSelected: (position) =>
              selectDestination(_destinationOrder[position]),
          onClose: () => _portalScaffold.currentState?.closeDrawer(),
          onSignOut: signOutFromDrawer,
        ),
        body: SafeArea(
          child: Row(
            children: [
              if (wide) sidebar(),
              Expanded(
                child: Column(
                  children: [
                    topbar(wide),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, pageBounds) {
                          final horizontalPadding = wide ? 28.0 : 16.0;
                          final extraSpace =
                              pageBounds.maxWidth -
                              1150 -
                              horizontalPadding * 2;

                          return Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal:
                                  horizontalPadding +
                                  (extraSpace > 0 ? extraSpace / 2 : 0),
                            ),
                            child: currentPage(),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  // ============================================================
  // SIDEBAR
  // ============================================================

  static const _destinationOrder = [0, 1, 2, 3, 7, 8, 9, 4, 5, 6];

  Widget sidebar() {
    return Container(
      width: 255,
      color: dark,
      padding: const EdgeInsets.all(18),
      child: ScrollableFlow(
        intrinsic: false,
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 14),
                const Wrap(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.white,
                      child: Icon(Icons.admin_panel_settings, color: dark),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Baddel Admin',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 35),
                ...List.generate(_destinationOrder.length, (position) {
                  final i = _destinationOrder[position];
                  final active = selectedIndex == i;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        selected: active,
                        selectedTileColor: const Color(0xFF374151),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: Icon(icons[i], color: Colors.white70),
                        trailing: attentionCount(i) > 0
                            ? sidebarCounter(attentionCount(i))
                            : null,
                        title: Text(
                          titles[i],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        onTap: () => selectDestination(i),
                      ),
                    ),
                  );
                }),
              ],
            ),
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: const Icon(Icons.arrow_back, color: Colors.redAccent),
                title: const Text(
                  'Log Out',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () async {
                  await signOutFromDrawer();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TOP BAR
  // ============================================================

  // Live admin activity, derived from existing Firestore documents.
  // No additional Firestore writes or security rules are required.
  DateTime _activityTime(Map<String, dynamic> data, List<String> fields) {
    for (final field in fields) {
      final value = data[field];
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Map<String, dynamic> _notice(
    String title,
    String detail,
    int page,
    DateTime when,
    IconData icon,
    String id,
  ) => {
    'id': id,
    'title': title,
    'detail': detail,
    'page': page,
    'when': when,
    'icon': icon,
  };

  List<Map<String, dynamic>> _activityItems(
    QuerySnapshot<Map<String, dynamic>> apps,
    QuerySnapshot<Map<String, dynamic>> userDocs,
    QuerySnapshot<Map<String, dynamic>> submissionDocs,
    QuerySnapshot<Map<String, dynamic>> supportDocs,
    QuerySnapshot<Map<String, dynamic>> changeDocs,
  ) {
    final items = <Map<String, dynamic>>[];
    for (final doc in apps.docs) {
      final d = doc.data();
      final status = value(d['status'], 'pending');
      items.add(
        _notice(
          status == 'pending'
              ? 'New partner application'
              : 'Partner application: ${label(status)}',
          value(d['businessName'], 'Partner'),
          1,
          _activityTime(d, [
            'reviewedAt',
            'updatedAt',
            'submittedAt',
            'createdAt',
          ]),
          Icons.business_center_outlined,
          doc.reference.path,
        ),
      );
    }
    for (final doc in userDocs.docs) {
      final d = doc.data();
      items.add(
        _notice(
          'Registered user',
          value(d['name'] ?? d['displayName'] ?? d['email'], 'User account'),
          2,
          _activityTime(d, ['createdAt', 'registeredAt', 'joinedAt']),
          Icons.person_add_alt_1_outlined,
          doc.reference.path,
        ),
      );
    }
    for (final doc in submissionDocs.docs) {
      final d = doc.data();
      final collected = d['status'] == 'collected';
      items.add(
        _notice(
          collected ? 'Collection completed' : 'Furniture submission',
          value(d['itemName'], 'Furniture item'),
          collected ? 4 : 3,
          _activityTime(
            d,
            collected
                ? ['collectedAt', 'updatedAt', 'createdAt']
                : ['createdAt', 'submittedAt', 'updatedAt'],
          ),
          collected
              ? Icons.local_shipping_outlined
              : Icons.inventory_2_outlined,
          doc.reference.path,
        ),
      );
    }
    for (final doc in supportDocs.docs) {
      final d = doc.data();
      final sender = doc.reference.path.startsWith('partnerApplications/')
          ? 'Partner'
          : 'User';
      items.add(
        _notice(
          'Support request Â· ${label(value(d['status'], 'open'))}',
          '$sender: ${value(d['subject'], 'Support request')}',
          5,
          _activityTime(d, ['createdAt', 'updatedAt']),
          Icons.support_agent_outlined,
          doc.reference.path,
        ),
      );
    }
    for (final doc in changeDocs.docs) {
      if (!doc.reference.path.startsWith('partnerApplications/')) {
        continue;
      }
      final d = doc.data();
      items.add(
        _notice(
          'Profile change Â· ${label(value(d['status'], 'pending'))}',
          value(d['businessName'], 'Partner profile'),
          6,
          _activityTime(d, ['createdAt', 'reviewedAt']),
          Icons.edit_document,
          doc.reference.path,
        ),
      );
    }
    items.sort(
      (a, b) => (b['when'] as DateTime).compareTo(a['when'] as DateTime),
    );
    return items;
  }

  int _adminNotificationCount = 0;

  Timer? _adminNotificationTimer;
  Timer? _adminSidebarTimer;

  bool _loadingAdminNotificationCount = false;

  Future<void> _refreshAdminNotificationCount() async {
    if (_loadingAdminNotificationCount || !mounted) return;

    _loadingAdminNotificationCount = true;

    try {
      final notifications = await _loadAdminNotifications();

      final count = notifications
          .where((item) => item['is_read'] != true)
          .length;

      if (mounted && count != _adminNotificationCount) {
        setState(() {
          _adminNotificationCount = count;
        });
      }
    } catch (_) {
      // Preserve the last successful count.
    } finally {
      _loadingAdminNotificationCount = false;
    }
  }

  int? _adminNotificationPage(Map<String, dynamic> data) {
    final type = value(data['notification_type'], '').toLowerCase();

    return switch (type) {
      'new_partner_application' => 1,
      'new_support_request' => 5,
      'assessment_review_required' => 7,
      'reward_verification_required' => 8,
      _ => null,
    };
  }

  Future<List<Map<String, dynamic>>> _loadAdminNotifications() async {
    final notifications = await NotificationService.getNotifications();

    return notifications
        .where((item) => _adminNotificationPage(item) != null)
        .toList();
  }

  Future<void> _markAllAdminNotificationsRead() async {
    final notifications = await _loadAdminNotifications();

    for (final item in notifications) {
      if (item['is_read'] == true) continue;

      final id = int.tryParse(item['notification_id'].toString());

      if (id != null) {
        await NotificationService.markAsRead(id);
      }
    }
  }

  IconData _adminNotificationIcon(Map<String, dynamic> data) {
    return switch (_adminNotificationPage(data)) {
      1 => Icons.business_center_outlined,
      2 => Icons.people_outline,
      3 => Icons.inventory_2_outlined,
      4 => Icons.local_shipping_outlined,
      5 => Icons.support_agent_outlined,
      6 => Icons.edit_document,
      7 => Icons.fact_check_outlined,
      8 => Icons.stars_outlined,
      _ => Icons.notifications_outlined,
    };
  }

  Future<void> _showAdminNotifications() async {
    const notificationColor = Color(0xFF374151);

    var notificationsFuture = _loadAdminNotifications();

    bool updating = false;

    await showNotificationDialog(
      context,
      title: 'Notifications',
      color: notificationColor,
      child: StatefulBuilder(
        builder: (popupContext, refreshPopup) {
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: notificationsFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () {
                      refreshPopup(() {
                        notificationsFuture = _loadAdminNotifications();
                      });
                    },
                    child: const Text(
                      'Unable to load notifications. Try again.',
                    ),
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final notifications = snapshot.data!;

              final unread = notifications
                  .where((item) => item['is_read'] != true)
                  .length;

              return Column(
                children: [
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFF5F8FA),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(
                          '$unread unread',
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: notificationColor,
                          ),
                          onPressed: unread == 0 || updating
                              ? null
                              : () async {
                                  refreshPopup(() => updating = true);

                                  try {
                                    await _markAllAdminNotificationsRead();

                                    await _refreshAdminNotificationCount();

                                    if (popupContext.mounted) {
                                      refreshPopup(() {
                                        notificationsFuture =
                                            _loadAdminNotifications();
                                      });
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      message(
                                        'Could not update notifications: $e',
                                      );
                                    }
                                  } finally {
                                    if (popupContext.mounted) {
                                      refreshPopup(() => updating = false);
                                    }
                                  }
                                },
                          child: const Text('Mark all as read'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: notifications.isEmpty
                        ? const Center(
                            child: Text(
                              'No notifications yet.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : ListView.separated(
                            itemCount: notifications.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final data = notifications[index];

                              final title = value(
                                data['title'],
                                'Notification',
                              );

                              final description = value(data['message'], '')
                                  .replaceAll(
                                    RegExp(
                                      r'\s*\(ID:\s*\d+\)',
                                      caseSensitive: false,
                                    ),
                                    '',
                                  )
                                  .replaceAll(RegExp(r'\s+#\d+\b'), '');

                              return NotificationEntry(
                                title: title,
                                message: description,
                                date: date(
                                  _adminApiTimestamp(data['created_at']),
                                ),
                                unread: data['is_read'] != true,
                                icon: _adminNotificationIcon(data),
                                color: notificationColor,
                                onTap: () async {
                                  if (updating) return;

                                  final id = int.tryParse(
                                    data['notification_id'].toString(),
                                  );

                                  if (id == null) return;

                                  refreshPopup(() => updating = true);

                                  try {
                                    if (data['is_read'] != true) {
                                      await NotificationService.markAsRead(id);
                                    }

                                    await _refreshAdminNotificationCount();

                                    if (!mounted || !popupContext.mounted) {
                                      return;
                                    }

                                    final page = _adminNotificationPage(data);

                                    if (page == null) {
                                      refreshPopup(() {
                                        notificationsFuture =
                                            _loadAdminNotifications();
                                      });

                                      return;
                                    }

                                    Navigator.of(popupContext).pop();

                                    setState(() {
                                      selectedIndex = page;

                                      switch (page) {
                                        case 7:
                                          final reviewId = int.tryParse(
                                            data['assessment_review_id']
                                                .toString(),
                                          );

                                          _assessmentNotificationReviewId =
                                              reviewId != null && reviewId > 0
                                              ? reviewId
                                              : null;

                                          _assessmentNavigationVersion++;
                                          break;
                                        case 1:
                                          _partnerFilter = 'all';
                                          _partnerApplicationsFuture =
                                              _loadPartnerApplications();
                                          break;
                                        case 2:
                                          _adminUsersFuture = _loadAdminUsers();
                                          break;
                                        case 3:
                                          _adminFurnitureFuture =
                                              _loadAdminFurniture();
                                          break;
                                        case 4:
                                          _adminCollectionsFuture =
                                              _loadAdminCollections();
                                          break;
                                        case 5:
                                          _adminSupportFuture =
                                              _loadAdminSupport();
                                          break;
                                        case 6:
                                          _adminChangesFuture =
                                              _loadAdminChanges();
                                          break;
                                      }
                                    });
                                  } catch (e) {
                                    if (mounted) {
                                      message(
                                        'Could not open notification: $e',
                                      );
                                    }
                                  } finally {
                                    if (popupContext.mounted) {
                                      refreshPopup(() => updating = false);
                                    }
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );

    await _refreshAdminNotificationCount();
  }

  Widget topbar(bool wide) => wide
      ? desktopTopbar()
      : Container(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 28 : 8,
            vertical: 12,
          ),
          color: Colors.white,
          child: Row(
            children: [
              if (!wide)
                IconButton(
                  tooltip: 'Open admin navigation',
                  icon: const Icon(Icons.menu_rounded),
                  onPressed: () => _portalScaffold.currentState?.openDrawer(),
                ),
              Expanded(
                child: Text(
                  titles[selectedIndex],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: wide ? 23 : 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Admin activity',
                onPressed: _showAdminNotifications,
                icon: notificationIcon(),
              ),
            ],
          ),
        );

  Widget desktopTopbar() {
    final currentAdmin = auth.currentUser;
    return Container(
      height: 82,
      padding: const EdgeInsets.symmetric(horizontal: 40),
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: Text(
              titles[selectedIndex],
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: dark,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Admin notifications',
            icon: notificationIcon(),
            onPressed: _showAdminNotifications,
          ),
          const SizedBox(width: 14),
          PopupMenuButton<String>(
            tooltip: 'Administrator profile',
            offset: const Offset(0, 45),
            itemBuilder: (context) => [
              const PopupMenuItem<String>(
                enabled: false,
                child: Wrap(
                  children: [
                    CircleAvatar(
                      backgroundColor: Color(0xFFE0F2FE),
                      child: Icon(Icons.admin_panel_settings, color: blue),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Baddel Admin',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: dark,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Email',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 5),
                    SelectableText(
                      currentAdmin?.email ?? 'No email available',
                      style: const TextStyle(color: dark),
                    ),
                  ],
                ),
              ),
            ],
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Wrap(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Color(0xFFE0F2FE),
                    child: Icon(Icons.person_rounded, color: dark, size: 20),
                  ),
                  SizedBox(width: 9),
                  Text('Administrator', style: TextStyle(color: dark)),
                  SizedBox(width: 4),
                  Icon(Icons.keyboard_arrow_down, color: dark),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PAGE NAVIGATION
  // ============================================================

  Widget lazyRecords({
    required int count,
    required Widget Function(int) itemBuilder,
    List<Widget> header = const [],
  }) {
    return ListView.builder(
      key: PageStorageKey<String>('admin-$selectedIndex-$_partnerFilter'),
      padding: const EdgeInsets.symmetric(vertical: 28),
      scrollCacheExtent: const ScrollCacheExtent.pixels(350),
      addAutomaticKeepAlives: true,
      addRepaintBoundaries: true,
      itemCount: header.length + count,
      itemBuilder: (context, index) {
        if (index < header.length) {
          return header[index];
        }

        return _AdminRetainedCard(child: itemBuilder(index - header.length));
      },
    );
  }

  Widget currentPage() {
    switch (selectedIndex) {
      case 9:
        return const AdminVouchersPage();
      case 8:
        return adminCollectionsPage(rewardsOnly: true);
      case 7:
        return AdminAssessmentReviewsPage(
          key: ValueKey(_assessmentNavigationVersion),
          initialReviewId: _assessmentNotificationReviewId,
          onChanged: () {
            _refreshPostgresSidebar();
            _refreshAdminNotificationCount();
          },
        );
      case 0:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: overview(),
        );
      case 1:
        return partnerApplications();
      case 2:
        return usersPage();
      case 3:
        return submissionsPage();
      case 4:
        return collectionsPage();
      case 5:
        return supportPage();
      case 6:
        return changesPage();
      default:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: overview(),
        );
    }
  }

  // ============================================================
  // 1. OVERVIEW
  // ============================================================

  Future<Map<String, dynamic>>? _overviewFuture;

  Future<Map<String, dynamic>> _loadOverview() async {
    final results = await Future.wait([
      ApiService.get('/admin-dashboard/statistics'),
      ApiService.get('/admin/partners'),
    ]);

    final statistics = Map<String, dynamic>.from(results[0] as Map);

    final applicationsResponse = Map<String, dynamic>.from(results[1] as Map);

    final applications = (applicationsResponse['applications'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    return {'statistics': statistics, 'applications': applications};
  }

  Widget overview() {
    return FutureBuilder<Map<String, dynamic>>(
      future: _overviewFuture ??= _loadOverview(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return error(snapshot.error);
        }

        if (!snapshot.hasData) {
          return loading();
        }

        final statistics = snapshot.data!['statistics'] as Map;
        final users = statistics['users'] as Map;
        final partners = statistics['partners'] as Map;
        final furniture = statistics['furniture'] as Map;

        final applications =
            snapshot.data!['applications'] as List<Map<String, dynamic>>;

        final pending = applications
            .where((item) => item['application_status'] == 'pending')
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            stats([
              stat(
                'Total Users',
                '${users['regular_users']}',
                Icons.people,
                blue,
                onTap: () => openOverviewPage(2),
              ),
              stat(
                'Approved Partners',
                '${partners['approved']}',
                Icons.business,
                green,
                onTap: () => openOverviewPage(1, filter: 'approved'),
              ),
              stat(
                'Pending Applications',
                '${partners['pending']}',
                Icons.pending,
                orange,
                onTap: () => openOverviewPage(1, filter: 'pending'),
              ),
              stat(
                'Submissions',
                '${furniture['total']}',
                Icons.inventory_2,
                blue,
                onTap: () => openOverviewPage(3),
              ),
            ]),
            const SizedBox(height: 30),
            heading('Needs your attention'),
            if (pending.isEmpty)
              empty('No pending partner applications')
            else
              ...pending.map(
                (d) => panel(
                  Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      leading: const Icon(Icons.business),
                      title: Text(value(d['company_name'])),
                      subtitle: Text(value(d['contact_name'])),
                      trailing: badge('pending'),
                      onTap: () {
                        openOverviewPage(1, filter: 'pending');
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // ============================================================
  // 2. PARTNER APPLICATIONS
  // ============================================================

  Future<List<_AdminPartnerRecord>>? _partnerApplicationsFuture;

  Future<List<_AdminPartnerRecord>> _loadPartnerApplications() async {
    final results = await Future.wait([
      ApiService.get('/admin/partners'),
      ApiService.get('/categories'),
    ]);

    final applications = results[0]['applications'] as List;
    final categoriesResponse = results[1];
    final categoryNames = <String, String>{};

    for (final category in categoriesResponse as List) {
      categoryNames[category['category_id'].toString()] =
          category['category_name'].toString();
    }

    return Future.wait(
      applications.map((item) async {
        final d = Map<String, dynamic>.from(item as Map);
        final id = d['partner_id'].toString();

        final details = <String, dynamic>{
          'application': d,
          'history': d['history'] ?? [],
        };

        final history = (details['history'] as List)
            .map(
              (entry) => <String, dynamic>{
                'action': entry['action'],
                'message': entry['message'],
                'at': _adminApiTimestamp(entry['created_at']),
              },
            )
            .toList();

        final categories = (d['category_ids'] as List? ?? [])
            .map((id) => categoryNames[id.toString()] ?? id.toString())
            .toList();

        return _AdminPartnerRecord(id, {
          'uid': d['user_id'],
          'partnerId': d['partner_id'],
          'status': d['application_status'],
          'businessName': d['company_name'],
          'contactName': d['contact_name'],
          'email': d['applicant_email'],
          'phone': d['applicant_phone'],
          'businessAddress': d['company_address'],
          'serviceArea': d['service_area'],
          'weeklyCapacity': d['weekly_capacity'],
          'businessType': d['business_type'],
          'furniturePurpose': d['furniture_purpose'],
          'categories': categories,
          'minimumCondition': d['minimum_condition'],
          'transportation': d['transportation'],
          'storage': d['storage'],
          'registrationNumber': d['commercial_registration'],
          'supportingLink': d['supporting_link'],
          'termsAccepted': d['terms_accepted'],
          'agreementApproved': d['agreement_approved'],
          'submittedAt': _adminApiTimestamp(d['created_at']),
          'reviewMessage': d['review_message'],
          'applicationHistory': history,
        });
      }),
    );
  }

  Timestamp? _adminApiTimestamp(dynamic raw) {
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? null : Timestamp.fromDate(parsed);
  }

  Widget partnerApplications() {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _partnerApplicationsFuture ??= _loadPartnerApplications(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return error(snapshot.error);
        }

        if (!snapshot.hasData) {
          return loading();
        }

        final docs = snapshot.data!.where((doc) {
          final d = doc.data();

          final matchesFilter =
              _partnerFilter == 'all' || d['status'] == _partnerFilter;

          return matchesFilter &&
              matchesSearch(_partnerSearch.text, [
                doc.id,
                d['uid'],
                d['partnerId'],
                d['businessName'],
                d['contactName'],
              ]);
        }).toList();

        docs.sort((a, b) {
          final ap = a.data()['status'] == 'pending';
          final bp = b.data()['status'] == 'pending';

          if (ap != bp) return ap ? -1 : 1;

          return 0;
        });

        return lazyRecords(
          count: docs.length,
          header: [
            adminSearch(
              _partnerSearch,
              'Search by business name, contact name or ID',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final filter in [
                  'all',
                  'approved',
                  'pending',
                  'rejected',
                  'more_info',
                ])
                  ChoiceChip(
                    label: Text(switch (filter) {
                      'approved' => 'Approved Partners',
                      'pending' => 'Pending Applications',
                      'rejected' => 'Rejected Applications',
                      'more_info' => 'More Information Requested',
                      _ => 'All Applications',
                    }),
                    selected: _partnerFilter == filter,
                    selectedColor: blue.withValues(alpha: 0.12),
                    onSelected: (_) {
                      if (_partnerFilter != filter) {
                        setState(() => _partnerFilter = filter);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (docs.isEmpty)
              empty(
                _partnerSearch.text.trim().isNotEmpty
                    ? 'No matching applications'
                    : switch (_partnerFilter) {
                        'approved' => 'No approved partners',
                        'pending' => 'No pending applications',
                        'rejected' => 'No rejected applications',
                        'more_info' =>
                          'No applications awaiting more information',
                        _ => 'No partner applications',
                      },
              ),
          ],
          itemBuilder: (index) {
            final doc = docs[index];
            final d = doc.data();
            final status = value(d['status'], 'pending');

            return panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.business, size: 32),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          value(d['businessName']),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      badge(status),
                    ],
                  ),
                  const Divider(height: 30),
                  info('Contact', d['contactName']),
                  info('Email', d['email']),
                  info('Phone', d['phone']),
                  info('Address', d['businessAddress']),
                  info('Service Area', d['serviceArea']),
                  info('Capacity', d['weeklyCapacity']),
                  info('Business Type', d['businessType']),
                  info('Furniture Purpose', d['furniturePurpose']),
                  info(
                    'Categories',
                    d['categories'] is List
                        ? (d['categories'] as List).join(', ')
                        : null,
                  ),
                  info('Condition', d['minimumCondition']),
                  info('Transportation', d['transportation']),
                  info('Storage', d['storage']),
                  info('Registration', d['registrationNumber']),
                  info('Supporting Link', d['supportingLink']),
                  info(
                    'Terms Accepted',
                    d['termsAccepted'] == true ? 'Yes' : 'No',
                  ),
                  info(
                    'Agreement Approved',
                    d['agreementApproved'] == true ? 'Yes' : 'Not finalized',
                  ),
                  info('Submitted', date(d['submittedAt'])),
                  if (d['reviewMessage'] != null)
                    info('Admin Feedback', d['reviewMessage']),
                  if (d['applicationHistory'] is List)
                    ExpansionTile(
                      key: PageStorageKey<String>('history-${doc.id}'),
                      title: const Text('Application History'),
                      maintainState: true,
                      children: [
                        ...(d['applicationHistory'] as List).map(
                          (entry) => Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              title: Text(value(entry['action'])),
                              subtitle: Text(
                                '${value(entry['message'], '')}\n'
                                '${date(entry['at'])}',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (status == 'pending') ...[
                    const SizedBox(height: 15),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton(
                          onPressed: processing
                              ? null
                              : () => reviewApplication(doc, 'rejected'),
                          child: const Text('Reject'),
                        ),
                        OutlinedButton(
                          onPressed: null,
                          child: const Text('Request More Information'),
                        ),
                        ElevatedButton(
                          onPressed: processing
                              ? null
                              : () => reviewApplication(doc, 'approved'),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // REVIEW PARTNER APPLICATION
  // ============================================================

  Future<void> reviewApplication(
    _AdminPartnerRecord doc,
    String decision,
  ) async {
    if (processing) return;

    if (decision != 'approved' && decision != 'rejected') {
      message('This review action is not supported.');
      return;
    }

    final response = await askMessage(
      'Review Partner Application',
      decision == 'approved'
          ? 'Confirm approval. The partner will receive the standard approval message.'
          : 'Write feedback for the partner',
      optional: decision == 'approved',
    );

    if (response == null || !mounted) return;

    if (decision == 'rejected') {
      if (response.trim().isEmpty) {
        message('A rejection reason is required.');
        return;
      }

      if (response.trim().length > 1000) {
        message('Feedback must not exceed 1000 characters.');
        return;
      }
    }

    setState(() => processing = true);

    try {
      await requireAdmin();

      final action = decision == 'approved' ? 'approve' : 'reject';

      await ApiService.patch(
        '/admin/partners/${doc.id}/$action',
        decision == 'rejected'
            ? {'review_message': response.trim()}
            : <String, dynamic>{},
      );

      if (!mounted) return;

      setState(() {
        _partnerApplicationsFuture = _loadPartnerApplications();
        _overviewFuture = _loadOverview();
      });

      message('Application ${label(decision)}');
    } catch (e) {
      message('Unable to review: $e');
    } finally {
      if (mounted) {
        setState(() => processing = false);
      }
    }
  }

  // ============================================================
  // 3. USERS
  // ============================================================

  Future<List<_AdminPartnerRecord>>? _adminUsersFuture;

  Future<List<_AdminPartnerRecord>> _loadAdminUsers() async {
    final response = await ApiService.get('/admin-users?role=user');

    return (response as List).map((item) {
      final d = Map<String, dynamic>.from(item as Map);

      return _AdminPartnerRecord(d['user_id'].toString(), {
        'userId': d['user_id'],
        'name': d['full_name'],
        'email': d['email'],
        'phone': d['phone'],
        'gender': d['gender'],
        'dateOfBirth': d['date_of_birth'],
        'role': d['role'],
        'status': d['is_active'] == true ? 'active' : 'inactive',
        'createdAt': _adminApiTimestamp(d['created_at']),
        'points': d['points'],
      });
    }).toList();
  }

  Widget usersPage() {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _adminUsersFuture ??= _loadAdminUsers(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return error(snapshot.error);
        if (!snapshot.hasData) return loading();

        final docs = snapshot.data!.where((doc) {
          final d = doc.data();

          return matchesSearch(_userSearch.text, [
            doc.id,
            d['uid'],
            d['userId'],
            d['name'],
            d['displayName'],
          ]);
        }).toList();

        return lazyRecords(
          count: docs.length,
          header: [
            adminSearch(_userSearch, 'Search by full name or user ID'),
            const SizedBox(height: 16),
            if (docs.isEmpty) empty('No users found'),
          ],
          itemBuilder: (index) {
            final doc = docs[index];
            final d = doc.data();

            final name = value(d['name'] ?? d['displayName'], 'Unnamed User');

            return panel(
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => showUserDetails(doc),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFFE0F2FE),
                      child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(value(d['email'])),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        const Text('Points'),
                        Text(value(d['points'], 'Unavailable')),
                      ],
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: 'View user details',
                      icon: const Icon(Icons.info_outline),
                      onPressed: () => showUserDetails(doc),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // USER DETAILS
  // ============================================================

  Widget userDetailField(String title, dynamic data) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 4),
          SelectableText(
            value(data),
            style: const TextStyle(
              color: dark,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget userHistory(
    String title,
    List<_AdminPartnerRecord>? records,
    String titleField,
  ) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        records == null ? title : '$title (${records.length})',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      children: [
        if (records == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Information currently unavailable.'),
          )
        else if (records.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No records yet.'),
          )
        else
          ...records.map((record) {
            final data = record.data();

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            value(data[titleField], 'Record'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        badge(value(data['status'], 'unknown')),
                      ],
                    ),
                    const SizedBox(height: 12),
                    userDetailField('Record ID', record.id),
                    userDetailField('Created', date(data['createdAt'])),
                    if (data['category'] != null)
                      userDetailField('Category', data['category']),
                    if (data['city'] != null)
                      userDetailField('City', data['city']),
                    if (data['district'] != null)
                      userDetailField('District', data['district']),
                    if (data['message'] != null)
                      userDetailField('Message', data['message']),
                    if (data['adminReply'] != null)
                      userDetailField('Admin Reply', data['adminReply']),
                    if (data['collectedAt'] != null)
                      userDetailField(
                        'Collected At',
                        date(data['collectedAt']),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> showUserDetails(_AdminPartnerRecord doc) async {
    final d = doc.data();

    final name = value(d['name'] ?? d['displayName'], 'Unnamed User');

    Map<String, dynamic> activity;

    try {
      final response = await ApiService.get('/admin-users/${doc.id}/activity');

      activity = Map<String, dynamic>.from(response as Map);
    } catch (e) {
      if (mounted) {
        message('Unable to retrieve user activity: $e');
      }
      return;
    }

    if (!mounted) return;

    List<_AdminPartnerRecord> records(String key, String idField) {
      return (activity[key] as List).map((item) {
        final row = Map<String, dynamic>.from(item as Map);

        return _AdminPartnerRecord(row[idField].toString(), {
          'itemName': row['title'],
          'subject': row['subject'],
          'status': row['status'],
          'category': row['category_name'],
          'city': row['city'],
          'district': row['district'],
          'message': row['message'],
          'adminReply': row['admin_response'],
          'createdAt': _adminApiTimestamp(row['created_at']),
          'collectedAt': _adminApiTimestamp(row['collected_at']),
        });
      }).toList();
    }

    final submissions = records('submissions', 'furniture_id');

    final collected = submissions.where((record) {
      return record.data()['status'] == 'collected';
    }).toList();

    final collections = records('collections', 'request_id');
    final support = records('support', 'support_id');

    final addresses = (activity['addresses'] as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFE0F2FE),
                child: Icon(Icons.person_outline, color: dark),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('User Details')),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          content: SizedBox(
            width: 650,
            height: MediaQuery.sizeOf(dialogContext).height * 0.65,
            child: ListView(
              children: [
                heading('Personal Information'),

                userDetailField('Full Name', name),
                userDetailField('Email', d['email']),
                userDetailField('Phone Number', d['phoneNumber'] ?? d['phone']),
                userDetailField('Gender', d['gender']),
                userDetailField('Date of Birth', d['dateOfBirth']),
                userDetailField('User ID', doc.id),
                userDetailField('Account Role', d['role']),
                userDetailField(
                  'Registration Date',
                  date(d['createdAt'] ?? d['registeredAt'] ?? d['joinedAt']),
                ),
                if (d['status'] != null)
                  userDetailField('Account Status', d['status']),

                const Divider(height: 30),

                heading('Account Activity'),

                userDetailField(
                  'Reward Points',
                  value(d['points'], 'Unavailable'),
                ),
                userDetailField(
                  'Total Furniture Submissions',
                  submissions.length,
                ),
                userDetailField('Collected Furniture', collected.length),
                userDetailField('Support Requests', support.length),

                const Divider(height: 30),

                heading('Saved Pickup Location'),

                if (addresses.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('The user has not saved a pickup address.'),
                  )
                else
                  for (final a in addresses) ...[
                    userDetailField('City', a['city']),
                    userDetailField('District', a['district']),
                    userDetailField('Street', a['street']),
                    userDetailField('Building Number', a['building']),
                    userDetailField('Pickup Instructions', a['instructions']),
                    userDetailField(
                      'Address Last Updated',
                      date(_adminApiTimestamp(a['updated_at'])),
                    ),
                    if (a != addresses.last) const Divider(height: 20),
                  ],

                const Divider(height: 30),

                heading('User History'),

                userHistory('Furniture Submissions', submissions, 'itemName'),

                userHistory('Collection History', collections, 'itemName'),

                userHistory('Support History', support, 'subject'),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // 4. SUBMISSIONS
  // ============================================================

  Widget submissionsPage() => adminFurniturePage();

  Widget collectionsPage() => adminCollectionsPage();

  Future<List<_AdminPartnerRecord>>? _adminCollectionsFuture;

  Future<List<_AdminPartnerRecord>> _loadAdminCollections() async {
    final response = await ApiService.get('/admin-collections?status=all');

    return (response as List).map((item) {
      final d = Map<String, dynamic>.from(item as Map);

      return _AdminPartnerRecord(d['request_id'].toString(), {
        'itemName': d['furniture_title'],
        'userId': d['owner_id'],
        'userName': d['owner_name'],
        'partnerId': d['partner_id'],
        'partnerName': d['partner_name'],
        'status': d['status'],
        'city': d['city'],
        'district': d['district'],
        'collectionMethod': d['collection_method'],
        'createdAt': _adminApiTimestamp(d['created_at']),
        'updatedAt': _adminApiTimestamp(d['updated_at']),
        'collectedAt': _adminApiTimestamp(d['collected_at']),
        'commissionAmount': d['commission_amount'],
        'paymentStatus': d['payment_status'],
        'assessmentStatus': d['detected_type'] == null
            ? 'awaiting_ai'
            : 'assessed',
        'awardedPoints': d['awarded_points'],
        'minimumPoints': d['estimated_points_min'],
        'maximumPoints': d['estimated_points_max'],
        'rejectionReason': d['rejection_reason'],
        'furnitureId': d['furniture_id'],
        'collectionRequestId': d['request_id'],
        'collectionImages': d['images'],
        'detectedType': d['detected_type'],
        'aiCondition': d['ai_condition'],
        'originalAiCondition': d['original_ai_condition'],
        'aiConfidence': d['ai_confidence'],
        'damageEvidence': d['damage_evidence_score'],
        'damageDescription': d['damage_description'],
        'sofaSeats': d['sofa_seats_estimate'],
        'partnerQuality': d['partner_quality'],
        'inspectionNotes': d['partner_inspection_notes'],
        'adminQuality': d['admin_quality'],
        'adminCategory': d['admin_reward_category'],
        'adminCondition': d['admin_reward_condition'],
        'adminSeats': d['admin_reward_sofa_seats'],
        'correctionReason': d['admin_reward_correction_reason'],
      });
    }).toList();
  }

  Widget adminCollectionPhotos(Map<String, dynamic> data) {
    final requestId = int.tryParse(data['collectionRequestId'].toString());

    final rawImages = data['collectionImages'];

    final imageIds = <int>[];

    if (rawImages is List) {
      for (final image in rawImages) {
        if (image is Map) {
          final id = int.tryParse(image['image_id'].toString());

          if (id != null && id > 0 && !imageIds.contains(id)) {
            imageIds.add(id);
          }
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Furniture Photos',
          style: TextStyle(
            color: dark,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 10),

        if (requestId == null || requestId <= 0 || imageIds.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('No furniture photographs available.'),
          )
        else
          SizedBox(
            height: 135,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: imageIds.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return _AdminCollectionPhoto(
                  key: ValueKey('$requestId-${imageIds[index]}'),
                  requestId: requestId,
                  imageId: imageIds[index],
                );
              },
            ),
          ),

        const SizedBox(height: 8),

        if (imageIds.isNotEmpty)
          const Text(
            'Select a photograph to enlarge it.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),

        const SizedBox(height: 12),
      ],
    );
  }

  int? calculateAdminRewardPreview(
    String category,
    String condition,
    String quality,
    int? seats,
  ) {
    const rules = <String, Map<String, List<int>>>{
      'chair': {
        'Good': [80, 100, 120],
        'Damaged': [40, 50, 60],
      },
      'table': {
        'Good': [160, 200, 240],
        'Damaged': [80, 100, 120],
      },
      'sofa': {
        'Good': [120, 150, 180],
        'Damaged': [60, 75, 90],
      },
    };

    final index = ['poor', 'average', 'good'].indexOf(quality);
    final values = rules[category]?[condition];

    if (index < 0 || values == null) return null;

    if (category == 'sofa') {
      if (seats == null || seats < 1 || seats > 11930464) {
        return null;
      }
      return values[index] * seats;
    }

    return values[index];
  }

  Future<Map<String, dynamic>?> showRewardVerification(
    Map<String, dynamic> data,
  ) async {
    final originalCategory = value(data['detectedType'], '').toLowerCase();

    final originalCondition = value(data['aiCondition'], '');

    final originalQuality = value(data['partnerQuality'], '').toLowerCase();

    final originalSeats = int.tryParse(data['sofaSeats'].toString());

    String category = ['chair', 'table', 'sofa'].contains(originalCategory)
        ? originalCategory
        : '';

    String condition = ['Good', 'Damaged'].contains(originalCondition)
        ? originalCondition
        : '';

    String quality = ['poor', 'average', 'good'].contains(originalQuality)
        ? originalQuality
        : '';

    final seatsController = TextEditingController(
      text: originalSeats?.toString() ?? '',
    );

    final reasonController = TextEditingController();

    try {
      final dialogRoute = DialogRoute<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, refresh) {
              final seats = category == 'sofa'
                  ? int.tryParse(seatsController.text.trim())
                  : null;

              final points = calculateAdminRewardPreview(
                category,
                condition,
                quality,
                seats,
              );

              final corrected =
                  category != originalCategory ||
                  condition != originalCondition ||
                  quality != originalQuality ||
                  seats != (originalCategory == 'sofa' ? originalSeats : null);

              final reasonRequired =
                  corrected || (category == 'sofa' && (seats ?? 0) > 6);

              final reason = reasonController.text.trim();

              final valid =
                  points != null &&
                  points > 0 &&
                  reason.length <= 1000 &&
                  (!reasonRequired || reason.isNotEmpty);

              Widget selection(
                String label,
                String selected,
                List<String> options,
                void Function(String) changed,
              ) {
                return DropdownButtonFormField<String>(
                  initialValue: options.contains(selected) ? selected : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: label,
                    border: const OutlineInputBorder(),
                  ),
                  items: options.map((option) {
                    return DropdownMenuItem(
                      value: option,
                      child: Text(
                        option[0].toUpperCase() + option.substring(1),
                      ),
                    );
                  }).toList(),
                  onChanged: (next) {
                    if (next != null) {
                      refresh(() => changed(next));
                    }
                  },
                );
              }

              return AlertDialog(
                backgroundColor: Colors.white,
                title: const Text(
                  'Reward Verification',
                  style: TextStyle(color: dark, fontWeight: FontWeight.bold),
                ),
                content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value(data['itemName'], 'Furniture'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),

                        adminCollectionPhotos(data),
                        const Divider(height: 24),
                        const Text(
                          'AI Assessment',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: dark,
                          ),
                        ),
                        const SizedBox(height: 8),

                        info('Category', originalCategory),
                        info('Condition', originalCondition),
                        info(
                          'Original AI Condition',
                          data['originalAiCondition'],
                        ),

                        if (originalCategory == 'sofa')
                          info('Estimated Seats', originalSeats),

                        info(
                          'Estimated Reward',
                          data['minimumPoints'] == null ||
                                  data['maximumPoints'] == null
                              ? 'Unavailable'
                              : "${data['minimumPoints']} - ${data['maximumPoints']} points",
                        ),

                        const Divider(height: 30),

                        const Text(
                          'Partner Inspection',
                          style: TextStyle(
                            color: dark,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        info('Quality', originalQuality),
                        info('Notes', data['inspectionNotes']),

                        const Divider(height: 30),

                        const Text(
                          'Final Verification',
                          style: TextStyle(
                            color: dark,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 14),

                        selection('Furniture Category', category, [
                          'chair',
                          'table',
                          'sofa',
                        ], (next) => category = next),

                        const SizedBox(height: 14),

                        selection('Furniture Condition', condition, [
                          'Good',
                          'Damaged',
                        ], (next) => condition = next),

                        const SizedBox(height: 14),

                        if (category == 'sofa') ...[
                          TextField(
                            controller: seatsController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Verified Sofa Seats',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => refresh(() {}),
                          ),
                          const SizedBox(height: 14),
                        ],

                        selection('Final Furniture Quality', quality, [
                          'poor',
                          'average',
                          'good',
                        ], (next) => quality = next),

                        const SizedBox(height: 14),

                        TextField(
                          controller: reasonController,
                          maxLength: 1000,
                          maxLines: 3,
                          decoration: InputDecoration(
                            labelText: reasonRequired
                                ? 'Verification Reason (Required)'
                                : 'Verification Notes (Optional)',
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => refresh(() {}),
                        ),

                        const SizedBox(height: 12),

                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: green.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Calculated Final Reward',
                                style: TextStyle(
                                  color: dark,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                points == null
                                    ? 'Complete verification'
                                    : '$points points',
                                style: const TextStyle(
                                  color: green,
                                  fontSize: 27,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'The backend confirms the final reward before crediting the user.',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: green,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: !valid
                        ? null
                        : () {
                            Navigator.pop(dialogContext, {
                              'quality': quality,
                              'category': category,
                              'condition': condition,
                              'sofa_seats': seats,
                              'correction_reason': reason.isEmpty
                                  ? null
                                  : reason,
                            });
                          },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Verify and Award Points'),
                  ),
                ],
              );
            },
          );
        },
      );

      final result = await Navigator.of(
        context,
        rootNavigator: true,
      ).push(dialogRoute);

      await dialogRoute.completed;

      return result;
    } finally {
      seatsController.dispose();
      reasonController.dispose();
    }
  }

  Future<void> _reviewAdminCollection(
    _AdminPartnerRecord record,
    bool verify,
  ) async {
    if (processing) return;

    final body = <String, dynamic>{};

    if (verify) {
      final result = await showRewardVerification(record.data());

      if (result == null || !mounted || processing) return;

      body.addAll(result);
    } else {
      final input = await askMessage(
        'Reject Collection',
        'Enter the reason for rejecting this collection',
        maxLength: 1000,
      );

      if (input == null || !mounted || processing) return;

      final reason = input.trim();

      if (reason.isEmpty || reason.length > 1000) {
        message('Enter a rejection reason of 1 to 1000 characters.');
        return;
      }

      body['rejection_reason'] = reason;
    }

    setState(() => processing = true);

    try {
      await requireAdmin();

      final action = verify ? 'verify' : 'reject';

      final response = await ApiService.patch(
        '/admin-collections/${record.id}/$action',
        body,
      );

      if (!mounted) return;

      setState(() {
        _adminCollectionsFuture = _loadAdminCollections();
        _overviewFuture = _loadOverview();
      });

      await _refreshPostgresSidebar();
      await _refreshAdminNotificationCount();

      if (!mounted) return;

      message(
        verify
            ? 'Collection verified. ${response['awarded_points']} points awarded.'
            : 'Collection rejected successfully.',
      );
    } catch (e) {
      if (mounted) {
        message('Unable to review collection: $e');
      }
    } finally {
      if (mounted) {
        setState(() => processing = false);
      }
    }
  }

  String _rewardVerificationFilter = 'all';

  Widget adminRecommendedReward(Map<String, dynamic> data) {
    final category = value(data['detectedType'], '').toLowerCase();
    final condition = value(data['aiCondition'], '');
    final quality = value(data['partnerQuality'], '').toLowerCase();
    final seats = int.tryParse(data['sofaSeats'].toString());

    final points = calculateAdminRewardPreview(
      category,
      condition,
      quality,
      seats,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6F8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD1D5DB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reward Breakdown',
            style: TextStyle(
              color: Color(0xFF1F2937),
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final grade in ['poor', 'average', 'good'])
                Container(
                  width: 135,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: quality == grade
                        ? const Color(0xFF1F2937)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        grade[0].toUpperCase() + grade.substring(1),
                        style: TextStyle(
                          color: quality == grade
                              ? Colors.white
                              : const Color(0xFF1F2937),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${calculateAdminRewardPreview(category, condition, grade, seats) ?? "Unavailable"} points',
                        style: TextStyle(
                          color: quality == grade
                              ? Colors.white
                              : const Color(0xFF1F2937),
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      if (quality == grade)
                        const Padding(
                          padding: EdgeInsets.only(top: 5),
                          child: Text(
                            'Partner selected',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          const Divider(height: 28),
          const Text(
            'Recommended User Reward',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            points == null ? 'Requires verification' : '$points points',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F2937),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            points == null
                ? 'Confirm the furniture details before awarding points.'
                : 'The user will receive $points points if the admin approves the partner inspection.',
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }

  Widget adminCollectionsPage({bool rewardsOnly = false}) {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _adminCollectionsFuture ??= _loadAdminCollections(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return error(snapshot.error);
        if (!snapshot.hasData) return loading();

        var docs = rewardsOnly
            ? snapshot.data!
                  .where(
                    (record) => [
                      'collected',
                      'verified',
                      'rejected',
                    ].contains(record.data()['status']),
                  )
                  .toList()
            : snapshot.data!;

        if (rewardsOnly) {
          if (_rewardVerificationFilter != 'all') {
            docs = docs.where((record) {
              return record.data()['status'] == _rewardVerificationFilter;
            }).toList();
          }

          docs.sort((a, b) {
            final aPending = a.data()['status'] == 'collected' ? 0 : 1;
            final bPending = b.data()['status'] == 'collected' ? 0 : 1;
            return aPending.compareTo(bPending);
          });
        }

        if (docs.isEmpty && !rewardsOnly) {
          return empty('No collections yet');
        }

        final rewardFilters = <String, String>{
          'all': 'All',
          'collected': 'Pending Verification',
          'verified': 'Verified',
          'rejected': 'Rejected',
        };

        return lazyRecords(
          header: rewardsOnly
              ? [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: rewardFilters.entries.map((entry) {
                        final selected = _rewardVerificationFilter == entry.key;

                        return ChoiceChip(
                          label: Text(entry.value),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: const Color(0xFF1F2937),
                          backgroundColor: Colors.white,
                          labelStyle: TextStyle(
                            color: selected
                                ? Colors.white
                                : const Color(0xFF1F2937),
                            fontWeight: FontWeight.w600,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _rewardVerificationFilter = entry.key;
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),
                  if (docs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text(
                          'No reward verifications found',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    ),
                ]
              : const [],
          count: docs.length,
          itemBuilder: (index) {
            final d = docs[index].data();
            final status = value(d['status'], 'unknown');

            final userName = value(d['userName'], 'Unknown user');

            final partnerName = value(d['partnerName'], 'Not assigned yet');

            final color = switch (status) {
              'collected' || 'verified' => const Color(0xFF10B981),
              'cancelled' || 'rejected' => const Color(0xFFDC2626),
              'pending' => const Color(0xFFD97706),
              _ => const Color(0xFF0284C7),
            };

            final statusIcon = switch (status) {
              'collected' || 'verified' => Icons.check_circle_outline,
              'cancelled' || 'rejected' => Icons.cancel_outlined,
              'pending' => Icons.schedule,
              _ => Icons.local_shipping_outlined,
            };

            return panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(statusIcon, color: color, size: 26),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value(d['itemName'], 'Furniture Item'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Collection Request',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          label(status),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  info('User', userName),
                  info('Partner', partnerName),
                  info('City', d['city']),
                  info('District', d['district']),
                  info('Collection', d['collectionMethod']),

                  info('Created', date(d['createdAt'])),

                  if (status == 'verified')
                    info('Awarded Points', d['awardedPoints']),

                  if (status == 'rejected')
                    info('Rejection Reason', d['rejectionReason']),

                  if (rewardsOnly) ...[
                    const Divider(height: 28),
                    adminCollectionPhotos(d),
                    info('AI Category', d['detectedType']),
                    info('AI Condition', d['aiCondition']),
                    if (d['detectedType'] == 'sofa')
                      info('AI Estimated Seats', d['sofaSeats']),
                    info('Partner Quality', d['partnerQuality']),
                    info('Inspection Notes', d['inspectionNotes']),
                    if (status == 'verified') ...[
                      info('Verified Quality', d['adminQuality']),
                      info('Verified Category', d['adminCategory']),
                      info('Verified Condition', d['adminCondition']),
                      if (d['adminCategory'] == 'sofa')
                        info('Verified Seats', d['adminSeats']),
                      if (d['correctionReason'] != null)
                        info('Verification Notes', d['correctionReason']),
                    ],
                  ],

                  if (status == 'collected' && rewardsOnly)
                    adminRecommendedReward(d),

                  if (status == 'collected') ...[
                    const SizedBox(height: 12),
                    info(
                      'AI Reward Range',
                      d['minimumPoints'] == null || d['maximumPoints'] == null
                          ? 'Awaiting AI assessment'
                          : '${d['minimumPoints']} - ${d['maximumPoints']} points',
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 12,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(180, 50),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: processing
                                ? null
                                : () =>
                                      _reviewAdminCollection(docs[index], true),
                            icon: const Icon(Icons.check_circle_outline),
                            label: const Text('Verify Reward'),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: red,
                              minimumSize: const Size(180, 50),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: processing
                                ? null
                                : () => _reviewAdminCollection(
                                    docs[index],
                                    false,
                                  ),
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('Reject Collection'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  ...[
                    if (status == 'collected' || status == 'verified')
                      info(
                        'Collected',
                        date(d['collectedAt'] ?? d['updatedAt']),
                      ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<List<_AdminPartnerRecord>>? _adminFurnitureFuture;

  Future<List<_AdminPartnerRecord>> _loadAdminFurniture() async {
    final response = await ApiService.get('/admin-furniture');

    return (response as List).map((item) {
      final d = Map<String, dynamic>.from(item as Map);

      return _AdminPartnerRecord(d['furniture_id'].toString(), {
        'itemName': d['title'],
        'description': d['description'],
        'userId': d['user_id'],
        'userName': d['owner_name'],
        'partnerId': d['partner_id'],
        'partnerName': d['partner_name'],
        'category': d['category_name'],
        'condition': d['condition'],
        'status': d['status'],
        'collectionStatus': d['collection_status'],
        'city': d['city'],
        'district': d['district'],
        'collectionMethod': d['collection_method'],
        'assessmentStatus': d['detected_type'] == null
            ? 'awaiting_ai'
            : 'assessed',
        'detectedType': d['detected_type'],
        'aiCondition': d['ai_condition'],
        'minimumPoints': d['estimated_points_min'],
        'maximumPoints': d['estimated_points_max'],
        'createdAt': _adminApiTimestamp(d['created_at']),
        'updatedAt': _adminApiTimestamp(d['updated_at']),
      });
    }).toList();
  }

  Widget adminFurniturePage() {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _adminFurnitureFuture ??= _loadAdminFurniture(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return error(snapshot.error);
        }

        if (!snapshot.hasData) {
          return loading();
        }

        final docs = snapshot.data!;

        if (docs.isEmpty) {
          return empty('No submissions yet');
        }

        return lazyRecords(
          count: docs.length,
          itemBuilder: (index) {
            final d = docs[index].data();

            final status = value(d['status'], 'submitted');

            final userName = value(d['userName'], 'Unknown user');

            final partnerName = value(
              d['partnerName'],
              d['partnerId'] == null ? 'Not assigned yet' : 'Unknown partner',
            );

            final color = switch (status) {
              'collected' => const Color(0xFF10B981),
              'cancelled' => const Color(0xFFDC2626),
              'pending' => const Color(0xFFD97706),
              _ => const Color(0xFF0284C7),
            };

            final statusIcon = switch (status) {
              'collected' => Icons.check_circle_outline,
              'cancelled' => Icons.cancel_outlined,
              'pending' => Icons.schedule,
              _ => Icons.local_shipping_outlined,
            };

            return panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(statusIcon, color: color, size: 26),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value(d['itemName'], 'Furniture Item'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Furniture Submission',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          label(status),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  info('User', userName),
                  info('Partner', partnerName),
                  info('City', d['city']),
                  info('District', d['district']),
                  info('Collection', d['collectionMethod']),

                  info(
                    'Assessment',
                    label(value(d['assessmentStatus'], 'awaiting_ai')),
                  ),
                  info('Category', d['category']),
                  info('Condition', d['condition']),
                  if (d['detectedType'] != null)
                    info('AI Detected Type', d['detectedType']),
                  if (d['aiCondition'] != null)
                    info('AI Condition', d['aiCondition']),
                  if (d['minimumPoints'] != null && d['maximumPoints'] != null)
                    info(
                      'Estimated Points',
                      '${d['minimumPoints']} - ${d['maximumPoints']}',
                    ),
                  if (d['collectionStatus'] != null)
                    info(
                      'Collection Status',
                      label(value(d['collectionStatus'])),
                    ),
                  info('Created', date(d['createdAt'])),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<List<_AdminPartnerRecord>>? _adminSupportFuture;

  Future<List<_AdminPartnerRecord>> _loadAdminSupport() async {
    final response = await ApiService.get('/admin-support?status=all');

    return (response as List).map((item) {
      final d = Map<String, dynamic>.from(item as Map);

      var subject = value(d['subject'], 'Support Request');
      var requestMessage = value(d['message'], '');
      var category = 'Uncategorized';

      final subjectCategory = RegExp(r'^\[([^\]]+)\]\s*').firstMatch(subject);

      final messageCategory = RegExp(
        r'^Category:\s*([^\r\n]+)\r?\n\s*',
        caseSensitive: false,
      ).firstMatch(requestMessage);

      if (subjectCategory != null) {
        category = subjectCategory.group(1)!.trim();
        subject = subject.substring(subjectCategory.end).trim();
      } else if (messageCategory != null) {
        category = messageCategory.group(1)!.trim();
        requestMessage = requestMessage.substring(messageCategory.end).trim();
      }

      return _AdminPartnerRecord(d['support_id'].toString(), {
        'userId': d['user_id'],
        'fullName': d['full_name'],
        'businessName': d['business_name'],
        'email': d['email'],
        'role': d['role'],
        'subject': subject,
        'category': category,
        'message': requestMessage,
        'adminReply': d['admin_response'],
        'status': d['status'],
        'createdAt': _adminApiTimestamp(d['created_at']),
        'updatedAt': _adminApiTimestamp(d['updated_at']),
        'repliedAt': _adminApiTimestamp(d['responded_at']),
      });
    }).toList();
  }

  Widget supportPage() {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _adminSupportFuture ??= _loadAdminSupport(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return error(snapshot.error);
        }

        if (!snapshot.hasData) {
          return loading();
        }

        final docs = snapshot.data!.toList();

        docs.sort((a, b) {
          const priority = <String, int>{
            'pending': 0,
            'in_progress': 1,
            'resolved': 3,
          };

          final aPriority = priority[a.data()['status']] ?? 2;
          final bPriority = priority[b.data()['status']] ?? 2;

          final statusOrder = aPriority.compareTo(bPriority);

          if (statusOrder != 0) {
            return statusOrder;
          }

          final x = a.data()['createdAt'];
          final y = b.data()['createdAt'];

          final aTime = x is Timestamp ? x.millisecondsSinceEpoch : 0;

          final bTime = y is Timestamp ? y.millisecondsSinceEpoch : 0;

          return bTime.compareTo(aTime);
        });

        final open = docs.where((d) => d.data()['status'] == 'pending').length;

        final progress = docs
            .where((d) => d.data()['status'] == 'in_progress')
            .length;

        final resolved = docs
            .where((d) => d.data()['status'] == 'resolved')
            .length;

        return lazyRecords(
          count: docs.length,
          header: [
            stats([
              stat(
                'Total Requests',
                '${docs.length}',
                Icons.support_agent,
                blue,
              ),
              stat('Open', '$open', Icons.mail_outline, orange),
              stat('In Progress', '$progress', Icons.pending_actions, blue),
              stat('Resolved', '$resolved', Icons.check_circle, green),
            ]),
            const SizedBox(height: 30),
            heading('Customer & Partner Support'),
            if (docs.isEmpty) empty('No support requests yet'),
          ],
          itemBuilder: (index) {
            final doc = docs[index];
            final d = doc.data();

            final isPartner = d['role'] == 'partner';

            final requestStatus = value(d['status'], 'pending');

            final reply = value(d['adminReply'], '');

            return panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.support_agent, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          value(d['subject'], 'Support Request'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      badge(requestStatus),
                    ],
                  ),
                  const Divider(height: 30),
                  info('From', isPartner ? 'Partner' : 'User'),
                  if (isPartner) ...[
                    info(
                      'Contact Name',
                      value(d['fullName'], 'Name unavailable'),
                    ),
                    info(
                      'Business Name',
                      value(d['businessName'], 'Business unavailable'),
                    ),
                  ] else
                    info('Full Name', value(d['fullName'], 'Name unavailable')),

                  info('Category', value(d['category'], 'Uncategorized')),
                  info('Submitted', date(d['createdAt'])),
                  const SizedBox(height: 12),
                  heading('Message'),
                  SelectableText(value(d['message'], '')),
                  if (reply.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    heading('Admin Reply'),
                    SelectableText(reply),
                    const SizedBox(height: 8),
                    Text(
                      'Replied: ${date(d['repliedAt'])}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: processing || requestStatus == 'resolved'
                            ? null
                            : () => replySupport(doc),
                        icon: const Icon(Icons.reply),
                        label: Text(
                          requestStatus == 'resolved'
                              ? 'Resolved'
                              : requestStatus == 'in_progress'
                              ? 'Reply & Resolve'
                              : 'Write Reply',
                        ),
                      ),
                      if (requestStatus == 'pending')
                        OutlinedButton(
                          onPressed: processing
                              ? null
                              : () => changeSupportStatus(doc, 'in_progress'),
                          child: const Text('In Progress'),
                        ),
                      if (requestStatus != 'resolved')
                        OutlinedButton(
                          onPressed: processing
                              ? null
                              : () => changeSupportStatus(doc, 'resolved'),
                          child: const Text('Mark Resolved'),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> replySupport(_AdminPartnerRecord doc) async {
    if (processing) return;

    final status = value(doc.data()['status'], 'pending');

    if (status == 'resolved') {
      message('This support request is already resolved.');
      return;
    }

    final resolving = status == 'in_progress';

    final reply = await askMessage(
      resolving
          ? 'Reply and Resolve Support Request'
          : 'Reply to Support Request',
      resolving
          ? 'Write the final response. This will resolve the request.'
          : 'Write your reply',
      initial: value(doc.data()['adminReply'], ''),
      maxLength: 5000,
    );

    if (reply == null || !mounted || processing) return;

    final cleanReply = reply.trim();

    if (cleanReply.isEmpty ||
        cleanReply.length > 5000 ||
        cleanReply.contains('\u0000')) {
      message('Please enter a valid reply of 1 to 5000 characters.');
      return;
    }

    await _updateAdminSupport(
      doc,
      resolving ? 'resolved' : 'in_progress',
      reply: cleanReply,
    );
  }

  Future<void> changeSupportStatus(
    _AdminPartnerRecord doc,
    String newStatus,
  ) async {
    if (processing) return;

    final currentStatus = value(doc.data()['status'], 'pending');

    if (currentStatus == 'resolved' || currentStatus == newStatus) {
      return;
    }

    String? reply;

    if (newStatus == 'resolved') {
      reply = await askMessage(
        'Resolve Support Request',
        'Enter or confirm the final response',
        initial: value(doc.data()['adminReply'], ''),
        maxLength: 5000,
      );

      if (reply == null || !mounted || processing) return;

      reply = reply.trim();

      if (reply.isEmpty || reply.length > 5000 || reply.contains('\u0000')) {
        message('A valid response is required to resolve this request.');
        return;
      }
    }

    await _updateAdminSupport(doc, newStatus, reply: reply);
  }

  Future<void> _updateAdminSupport(
    _AdminPartnerRecord doc,
    String status, {
    String? reply,
  }) async {
    if (!mounted || processing) return;

    setState(() => processing = true);

    try {
      await requireAdmin();

      await ApiService.patch('/admin-support/${doc.id}/status', {
        'status': status,
        'admin_response': ?reply,
      });

      if (!mounted) return;

      setState(() {
        _adminSupportFuture = _loadAdminSupport();
        _overviewFuture = _loadOverview();
      });

      message(
        status == 'resolved'
            ? 'Support request resolved successfully.'
            : reply != null
            ? 'Reply sent successfully.'
            : 'Support request marked as in progress.',
      );
    } catch (e) {
      if (mounted) {
        message('Unable to update support request: $e');
      }
    } finally {
      if (mounted) {
        setState(() => processing = false);
      }
    }
  }

  // ============================================================
  // PROFILE CHANGE REQUESTS
  // ============================================================

  Future<List<_AdminPartnerRecord>>? _adminChangesFuture;

  String _adminChangeFieldName(String field) {
    const names = <String, String>{
      'company_name': 'Business Name',
      'contact_name': 'Contact Name',
      'company_address': 'Business Address',
      'commercial_registration': 'Commercial Registration',
      'city': 'City',
      'description': 'Description',
      'service_area': 'Service Area',
      'weekly_capacity': 'Weekly Capacity',
      'business_type': 'Business Type',
      'furniture_purpose': 'Furniture Purpose',
      'minimum_condition': 'Minimum Condition',
      'transportation': 'Transportation',
      'storage': 'Storage',
      'supporting_link': 'Supporting Link',
      'category_ids': 'Furniture Categories',
    };

    return names[field] ?? label(field);
  }

  Future<List<_AdminPartnerRecord>> _loadAdminChanges() async {
    final response = await ApiService.get('/admin/change-requests');

    final rows = response['change_requests'] as List;

    return Future.wait(
      rows.map((item) async {
        final d = Map<String, dynamic>.from(item as Map);
        final id = d['change_id'].toString();

        final detail = await ApiService.get('/admin/change-requests/$id');

        final request = Map<String, dynamic>.from(
          detail['change_request'] as Map,
        );

        final partner = Map<String, dynamic>.from(
          detail['current_partner'] as Map,
        );

        final changes = Map<String, dynamic>.from(
          request['requested_changes'] as Map,
        );

        return _AdminPartnerRecord(id, {
          'partnerId': request['partner_id'],
          'businessName': partner['company_name'],
          'contactName': partner['contact_name'],
          'requestedChanges': changes,
          'reason': request['reason'],
          'status': request['status'],
          'reviewMessage': request['admin_response'],
          'createdAt': _adminApiTimestamp(request['created_at']),
          'reviewedAt': _adminApiTimestamp(request['reviewed_at']),
        });
      }),
    );
  }

  Widget changesPage() {
    return FutureBuilder<List<_AdminPartnerRecord>>(
      future: _adminChangesFuture ??= _loadAdminChanges(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return error(snapshot.error);
        }

        if (!snapshot.hasData) {
          return loading();
        }

        final docs = snapshot.data!.toList();

        docs.sort((a, b) {
          final ap = a.data()['status'] == 'pending';

          final bp = b.data()['status'] == 'pending';

          if (ap != bp) {
            return ap ? -1 : 1;
          }

          final x = a.data()['createdAt'];
          final y = b.data()['createdAt'];

          final xt = x is Timestamp ? x.millisecondsSinceEpoch : 0;

          final yt = y is Timestamp ? y.millisecondsSinceEpoch : 0;

          return yt.compareTo(xt);
        });

        final pending = docs
            .where((d) => d.data()['status'] == 'pending')
            .length;

        return lazyRecords(
          count: docs.length,
          header: [
            stats([
              stat(
                'Total Requests',
                '${docs.length}',
                Icons.edit_document,
                blue,
              ),
              stat('Pending Review', '$pending', Icons.pending_actions, orange),
            ]),
            const SizedBox(height: 28),
            heading('Partner Profile Change Requests'),
            if (docs.isEmpty) empty('No profile change requests'),
          ],
          itemBuilder: (index) {
            final doc = docs[index];
            final d = doc.data();

            final requestStatus = value(d['status'], 'pending');

            return panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.business, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          value(d['businessName']),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      badge(requestStatus),
                    ],
                  ),
                  const Divider(height: 28),
                  info('Partner ID', d['partnerId']),
                  info('Business Name', d['businessName']),
                  info('Contact Name', d['contactName']),
                  const SizedBox(height: 12),
                  heading('Requested Changes'),
                  for (final entry
                      in (d['requestedChanges'] is Map
                              ? Map<String, dynamic>.from(
                                  d['requestedChanges'] as Map,
                                )
                              : <String, dynamic>{})
                          .entries)
                    info(
                      _adminChangeFieldName(entry.key),
                      entry.value is List
                          ? (entry.value as List).join(', ')
                          : entry.value,
                    ),
                  const SizedBox(height: 12),

                  info('Reason', d['reason']),
                  info('Requested', date(d['createdAt'])),
                  if (d['reviewMessage'] != null)
                    info('Admin Response', d['reviewMessage']),
                  if (requestStatus == 'pending' &&
                      d['requestedChanges'] is Map &&
                      (d['requestedChanges'] as Map).isNotEmpty) ...[
                    const SizedBox(height: 15),
                    Wrap(
                      spacing: 12,
                      children: [
                        OutlinedButton.icon(
                          onPressed: processing
                              ? null
                              : () => reviewChange(doc, 'rejected'),
                          icon: const Icon(Icons.close),
                          label: const Text('Reject'),
                        ),
                        ElevatedButton.icon(
                          onPressed: processing
                              ? null
                              : () => reviewChange(doc, 'approved'),
                          icon: const Icon(Icons.check),
                          label: const Text('Approve'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> reviewChange(_AdminPartnerRecord doc, String decision) async {
    if (processing) return;

    if (doc.data()['status'] != 'pending') {
      message('This request has already been reviewed.');
      return;
    }

    if (decision != 'approved' && decision != 'rejected') {
      return;
    }

    final approved = decision == 'approved';

    final response = await askMessage(
      approved ? 'Approve Profile Changes' : 'Reject Profile Changes',
      'Write a response to the partner',
      optional: approved,
      maxLength: 1000,
    );

    if (response == null || !mounted || processing) return;

    final cleanResponse = response.trim();

    if (cleanResponse.length > 1000) {
      message('Response must not exceed 1000 characters.');
      return;
    }

    if (!approved && cleanResponse.isEmpty) {
      message('A rejection reason is required.');
      return;
    }

    setState(() => processing = true);

    try {
      await requireAdmin();

      final action = approved ? 'approve' : 'reject';

      await ApiService.patch('/admin/change-requests/${doc.id}/$action', {
        'admin_response': cleanResponse,
      });

      if (!mounted) return;

      setState(() {
        _adminChangesFuture = _loadAdminChanges();
        _partnerApplicationsFuture = _loadPartnerApplications();
        _overviewFuture = _loadOverview();
      });

      message(
        approved
            ? 'Profile changes approved successfully.'
            : 'Profile change request rejected successfully.',
      );
    } catch (e) {
      if (mounted) {
        message('Unable to review request: $e');
      }
    } finally {
      if (mounted) {
        setState(() => processing = false);
      }
    }
  }

  // ============================================================
  // SHARED ADMIN MESSAGE DIALOG
  // ============================================================

  Future<String?> askMessage(
    String title,
    String hint, {
    bool optional = false,
    String initial = '',
    int maxLength = 1000,
  }) async {
    final controller = TextEditingController(text: initial);
    bool invalid = false;

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: Text(title),
                content: SizedBox(
                  width: 480,
                  child: TextField(
                    controller: controller,
                    maxLines: 5,
                    maxLength: maxLength,
                    decoration: InputDecoration(
                      labelText: hint,
                      errorText: invalid ? 'Please write a response.' : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final text = controller.text.trim();

                      if (!optional && text.isEmpty) {
                        setDialogState(() => invalid = true);
                        return;
                      }

                      Navigator.pop(dialogContext, text);
                    },
                    child: const Text('Confirm'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }
}

class _AdminRetainedCard extends StatefulWidget {
  final Widget child;

  const _AdminRetainedCard({required this.child});

  @override
  State<_AdminRetainedCard> createState() => _AdminRetainedCardState();
}

class _AdminRetainedCardState extends State<_AdminRetainedCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RepaintBoundary(child: widget.child);
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'admin');
}

class _AdminPartnerRecord {
  final String id;
  final Map<String, dynamic> _data;

  const _AdminPartnerRecord(this.id, this._data);

  Map<String, dynamic> data() => _data;
}

class _AdminCollectionPhoto extends StatefulWidget {
  final int requestId;
  final int imageId;

  const _AdminCollectionPhoto({
    super.key,
    required this.requestId,
    required this.imageId,
  });

  @override
  State<_AdminCollectionPhoto> createState() => _AdminCollectionPhotoState();
}

class _AdminCollectionPhotoState extends State<_AdminCollectionPhoto> {
  late Future<Uint8List> _photo;

  @override
  void initState() {
    super.initState();
    _photo = _loadPhoto();
  }

  Future<Uint8List> _loadPhoto() {
    return AssessmentService.getAdminCollectionPhoto(
      requestId: widget.requestId,
      imageId: widget.imageId,
    );
  }

  @override
  void didUpdateWidget(covariant _AdminCollectionPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.requestId != widget.requestId ||
        oldWidget.imageId != widget.imageId) {
      _photo = _loadPhoto();
    }
  }

  void _retry() {
    setState(() {
      _photo = _loadPhoto();
    });
  }

  void _enlarge(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          child: SizedBox(
            width: 750,
            height: 600,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Furniture Photograph',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 165,
      height: 135,
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<Uint8List>(
        future: _photo,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: SizedBox(
                width: 25,
                height: 25,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }

          if (snapshot.hasError ||
              !snapshot.hasData ||
              snapshot.data!.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.grey,
                    size: 28,
                  ),
                  const Text(
                    'Photo unavailable',
                    style: TextStyle(fontSize: 12),
                  ),
                  TextButton(onPressed: _retry, child: const Text('Retry')),
                ],
              ),
            );
          }

          final bytes = snapshot.data!;

          return InkWell(
            onTap: () => _enlarge(bytes),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.grey,
                      ),
                    );
                  },
                ),
                const Positioned(
                  right: 8,
                  bottom: 8,
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: Colors.black54,
                    child: Icon(Icons.zoom_in, size: 19, color: Colors.white),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
