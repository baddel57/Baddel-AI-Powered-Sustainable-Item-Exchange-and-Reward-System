import '../core/services/assessment_service.dart';

import 'dart:typed_data';

import '../core/layout/app_toast.dart';
import '../core/services/partner_service.dart';
import '../core/services/api_service.dart';
import '../core/services/support_service.dart';
import '../core/layout/responsive_layout.dart';
import '../core/layout/notification_dialog.dart';
import '../core/layout/portal_drawer.dart';

import '../core/services/notification_service.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'partner_profile_screen.dart';
import 'login_screen.dart';

class PartnerDashboardScreen extends StatefulWidget {
  const PartnerDashboardScreen({super.key});

  @override
  State<PartnerDashboardScreen> createState() => _PartnerDashboardScreenState();
}

class _PartnerDashboardScreenState extends State<PartnerDashboardScreen> {
  static const blue = Color(0xFF0EA5E9);
  static const darkBlue = Color(0xFF0369A1);
  static const background = Color(0xFFF7FAFC);

  static const grayText = Color(0xFF6B7280);
  static const border = Color(0xFFE5E7EB);

  final FirebaseAuth auth = FirebaseAuth.instance;

  final _portalScaffold = GlobalKey<ScaffoldState>();
  int selectedIndex = 0;
  String? highlightedSupportRequestId;
  bool signingOut = false;
  final Set<String> busyItems = {};

  late final _partnerStream = _partnerUpdates();

  Stream<Map<String, dynamic>> _partnerUpdates() async* {
    final sessionUid = uid;

    while (mounted && uid.isNotEmpty && uid == sessionUid) {
      final account = await ApiService.get('/users/me');
      final partner = await PartnerService.getPartner();

      if (!mounted || uid != sessionUid) return;

      if (account is! Map ||
          account['role'] != 'partner' ||
          account['is_active'] != true ||
          partner['application_status'] != 'approved' ||
          partner['agreement_approved'] != true ||
          partner['terms_accepted'] != true) {
        throw const ApiException('Approved partner access required.');
      }

      yield {
        ...partner,
        'status': partner['application_status'],
        'termsAccepted': partner['terms_accepted'],
        'businessName': partner['company_name'],
        'contactName': partner['contact_name'],
      };

      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  late Future<List<PartnerRecord>> _assignmentsFuture =
      PartnerDashboardData.loadCollections();
  late Future<List<PartnerRecord>> _matchesFuture =
      PartnerDashboardData.loadMatches();
  late Future<List<PartnerRecord>> _notificationsFuture =
      PartnerDashboardData.loadNotifications();

  void _refreshData() {
    if (!mounted) return;
    setState(() {
      _assignmentsFuture = PartnerDashboardData.loadCollections();
      _matchesFuture = PartnerDashboardData.loadMatches();
      _notificationsFuture = PartnerDashboardData.loadNotifications();
    });
  }

  late Future<List<Map<String, dynamic>>> _supportFuture =
      SupportService.getRequests();

  void _refreshSupport() {
    if (mounted) {
      setState(() {
        _supportFuture = SupportService.getRequests();
      });
    }
  }

  static const titles = [
    'Overview',
    'Matches',
    'Awaiting Pickup',
    'History',
    'Help Center',
  ];

  String get uid => auth.currentUser?.uid ?? '';

  String value(dynamic input, [String fallback = 'Not provided']) {
    if (input == null) return fallback;
    final result = input.toString().trim();
    return result.isEmpty ? fallback : result;
  }

  String status(Map<String, dynamic> data) =>
      value(data['status'], '').toLowerCase();

  String titleOf(Map<String, dynamic> data) {
    for (final key in ['itemName', 'title', 'name']) {
      final result = value(data[key], '');
      if (result.isNotEmpty) return result;
    }
    return 'Furniture Item';
  }

  String locationOf(Map<String, dynamic> data) {
    final district = value(data['district'], '').trim();
    final city = value(data['city'], '').trim();

    final parts = [
      if (district.isNotEmpty) district,
      if (city.isNotEmpty) city,
    ];

    return parts.isEmpty ? 'Location unavailable' : parts.join(', ');
  }

  String dateOf(dynamic input, {bool includeTime = false}) {
    final parsed = input is DateTime
        ? input
        : input is String
        ? DateTime.tryParse(input.trim())
        : null;

    if (parsed == null) {
      return 'Date unavailable';
    }

    final date = parsed.toLocal();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    final formattedDate = '${date.day} ${months[date.month - 1]} ${date.year}';

    if (!includeTime) {
      return formattedDate;
    }

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$formattedDate, $hour:$minute $period';
  }

  void message(String text) {
    if (!mounted) return;

    _showPortalToast(context, SnackBar(content: Text(text)));
  }

  Future<bool> confirm(String title, String description, String action) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );

    return result == true;
  }

  // ============================================================
  // 1. ACCEPT ITEM
  //
  // This operation does NOT read the user's private submission.
  //
  // The three Firestore documents are updated atomically:
  //
  // partnerMatches:
  //   available -> assigned
  //
  // partnerAssignments:
  //   new document with status accepted
  //
  // user submission:
  //   pending -> accepted
  //
  // Firestore security rules validate the linked records.
  // ============================================================

  Future<void> acceptItem(
    String matchId,
    Map<String, dynamic> matchData,
  ) async {
    if (busyItems.contains(matchId)) return;

    final approved = await confirm(
      'Accept Item',
      'Accept this furniture collection request? '
          'It will move to Awaiting Pickup and stay there '
          'until you confirm collection.',
      'Accept',
    );

    if (!approved || !mounted) return;

    setState(() {
      busyItems.add(matchId);
    });

    try {
      if (uid.isEmpty) {
        throw Exception('Please log in again.');
      }

      await PartnerService.acceptMatch(int.parse(matchId));
      _refreshData();
      if (!mounted) return;

      setState(() {
        selectedIndex = 2;
      });

      message('Item accepted! It is now Awaiting Pickup.');
    } on FirebaseException catch (error) {
      message('Could not accept item: ${error.message ?? error.code}');
    } catch (error) {
      message('Could not accept item: $error');
    } finally {
      if (mounted) {
        setState(() {
          busyItems.remove(matchId);
        });
      }
    }
  }

  // ============================================================
  // 2. DECLINE ITEM
  //
  // A declined item remains available to other partners.
  // It disappears from this partner's Matches screen.
  // ============================================================

  Future<void> declineItem(String matchId) async {
    if (busyItems.contains(matchId)) return;

    final approved = await confirm(
      'Decline Item',
      'Decline this request? It will remain available '
          'for other collection partners.',
      'Decline',
    );

    if (!approved || !mounted) return;

    setState(() {
      busyItems.add(matchId);
    });

    try {
      await PartnerService.declineMatch(int.parse(matchId));
      _refreshData();

      message('Item declined.');
    } on FirebaseException catch (error) {
      message('Could not decline item: ${error.message ?? error.code}');
    } catch (error) {
      message('Could not decline item: $error');
    } finally {
      if (mounted) {
        setState(() {
          busyItems.remove(matchId);
        });
      }
    }
  }

  // ============================================================
  // 3. MARK ITEM AS COLLECTED
  //
  // Only accepted assignments can be marked collected.
  //
  // partnerAssignments:
  //   accepted -> collected
  //
  // user submission:
  //   accepted -> collected
  //
  // Both writes happen in the same batch.
  // ============================================================

  Future<void> collectItem(
    String assignmentId,
    Map<String, dynamic> assignmentData,
  ) async {
    if (busyItems.contains(assignmentId)) return;

    if (status(assignmentData) == 'accepted') {
      final now = DateTime.now();
      final day = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: now,
        lastDate: now.add(const Duration(days: 365)),
      );
      if (day == null || !mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );
      if (time == null || !mounted) return;
      final scheduled = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
      if (!scheduled.isAfter(DateTime.now())) {
        message('Choose a future pickup time.');
        return;
      }
      setState(() {
        busyItems.add(assignmentId);
      });
      try {
        await PartnerService.scheduleCollection(
          int.parse(assignmentId),
          scheduled,
        );
        _refreshData();
        message('Pickup scheduled.');
      } catch (error) {
        message('Could not schedule pickup: $error');
      } finally {
        if (mounted) {
          setState(() {
            busyItems.remove(assignmentId);
          });
        }
      }
      return;
    }
    final inspection = await showCollectionInspection(assignmentData);

    if (inspection == null || !mounted) return;
    if (busyItems.contains(assignmentId)) return;

    setState(() {
      busyItems.add(assignmentId);
    });

    try {
      if (uid.isEmpty) {
        throw Exception('Please log in again.');
      }

      await PartnerService.confirmCollection(
        int.parse(assignmentId),
        quality: inspection['quality']!,
        notes: inspection['notes']!,
      );
      _refreshData();

      if (!mounted) return;

      setState(() {
        selectedIndex = 3;
      });

      message('Collection confirmed! Item moved to History.');
    } on FirebaseException catch (error) {
      message('Could not mark collected: ${error.message ?? error.code}');
    } catch (error) {
      message('Could not mark collected: $error');
    } finally {
      if (mounted) {
        setState(() {
          busyItems.remove(assignmentId);
        });
      }
    }
  }

  // ============================================================
  // 4. AUTHENTICATION AND PROFILE
  // ============================================================

  void openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PartnerProfileScreen()),
    );
  }

  Future<void> logOut() async {
    if (signingOut) return;

    setState(() {
      signingOut = true;
    });

    try {
      await auth.signOut();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (error) {
      message('Could not log out: $error');
    } finally {
      if (mounted) {
        setState(() {
          signingOut = false;
        });
      }
    }
  }

  Future<void> markNotificationRead(String id) async {
    try {
      await NotificationService.markAsRead(int.parse(id));
      if (mounted) {
        setState(() {
          _notificationsFuture = PartnerDashboardData.loadNotifications();
        });
      }
    } catch (error) {
      message('Could not update notification: $error');
    }
  }

  Future<void> openPartnerNotification(
    String notificationId,
    Map<String, dynamic> data,
  ) async {
    final type = value(data['type'], '').toLowerCase();
    final title = value(
      data['title'],
      'Baddel Update',
    ).replaceAll('Partner Change Request', 'Profile Change Request');
    final message = value(data['message'], '')
        .replaceAll(RegExp(r'\s*\(ID:\s*\d+\)', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+#\d+\b'), '');
    final heading = title.toLowerCase();

    if (data['isRead'] != true) {
      await markNotificationRead(notificationId);
    }

    if (!mounted) return;

    if (type.contains('profile_change') ||
        type.contains('partner_change') ||
        heading.contains('change request')) {
      openProfile();
      return;
    }

    if (type.contains('support')) {
      final requestId = value(data['supportRequestId'], '');

      setState(() {
        highlightedSupportRequestId = requestId.isEmpty ? null : requestId;
        selectedIndex = 4;
      });

      _refreshSupport();
      return;
    }

    if (type.contains('completed') || type.contains('collected')) {
      setState(() {
        selectedIndex = 3;
      });
      return;
    }

    if (type.contains('collection') ||
        type.contains('pickup') ||
        type.contains('assignment')) {
      setState(() {
        selectedIndex = 2;
      });
      return;
    }

    if (type.contains('match')) {
      setState(() {
        selectedIndex = 1;
      });
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 5. SHARED UI COMPONENTS
  // ============================================================

  Widget card(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: child,
    );
  }

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Text(
        title,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget emptyState(IconData icon, String title, String subtitle) {
    return card(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(icon, color: blue, size: 45),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 7),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: grayText),
            ),
          ],
        ),
      ),
    );
  }

  Widget statCard(String title, int count, IconData icon) {
    final page = switch (title) {
      'New Matches' => 1,
      'Awaiting Pickup' => 2,
      'Collected' => 3,
      _ => 0,
    };

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        mouseCursor: SystemMouseCursors.click,
        onTap: () {
          setState(() {
            selectedIndex = page;
          });
        },
        child: Container(
          width: 230,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: blue, size: 30),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: grayText,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 17),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(title, style: const TextStyle(color: grayText)),
            ],
          ),
        ),
      ),
    );
  }

  Widget detail(String label, String detailValue) =>
      ResponsiveDetail(label: label, value: detailValue);

  Widget actionButton({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.check),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: blue,
        foregroundColor: Colors.white,
      ),
    );
  }

  // ============================================================
  // 6. MAIN API DATA
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (uid.isEmpty) {
      return const Scaffold(body: Center(child: Text('Please log in.')));
    }

    return StreamBuilder<Map<String, dynamic>>(
      stream: _partnerStream,
      builder: (context, partnerSnapshot) {
        if (partnerSnapshot.hasError) {
          return errorScreen(
            'Could not load partner: ${partnerSnapshot.error}',
          );
        }

        if (!partnerSnapshot.hasData) {
          return loadingScreen();
        }

        final partner = partnerSnapshot.data!;

        if (status(partner) != 'approved' || partner['termsAccepted'] != true) {
          return errorScreen('Your partner account is not approved.');
        }

        return FutureBuilder<List<PartnerRecord>>(
          future: _assignmentsFuture,
          builder: (context, assignmentSnapshot) {
            if (assignmentSnapshot.hasError) {
              return errorScreen(
                'Could not load assignments: '
                '${assignmentSnapshot.error}',
              );
            }

            if (!assignmentSnapshot.hasData) {
              return loadingScreen();
            }

            final assignments = assignmentSnapshot.data!;

            final pickup = assignments
                .where(
                  (doc) =>
                      ['accepted', 'scheduled'].contains(status(doc.data())),
                )
                .toList();

            final history = assignments
                .where((doc) => status(doc.data()) == 'collected')
                .toList();

            return FutureBuilder<List<PartnerRecord>>(
              future: _matchesFuture,
              builder: (context, matchSnapshot) {
                final matches = matchSnapshot.data ?? [];

                return layout(
                  partner,
                  matches,
                  pickup,
                  history,
                  matchSnapshot.hasError ? '${matchSnapshot.error}' : null,
                  !matchSnapshot.hasData && !matchSnapshot.hasError,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget loadingScreen() {
    return const Scaffold(
      backgroundColor: background,
      body: Center(child: CircularProgressIndicator(color: blue)),
    );
  }

  Widget errorScreen(String error) {
    return Scaffold(
      backgroundColor: background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(error, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  // ============================================================
  // 7. DASHBOARD LAYOUT
  // ============================================================

  Widget layout(
    Map<String, dynamic> partner,
    List<PartnerRecord> matches,
    List<PartnerRecord> pickup,
    List<PartnerRecord> history,
    String? matchesError,
    bool matchesLoading,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1050;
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
            title: 'Partner Portal',
            account: value(partner['businessName'], 'Baddel partner'),
            destinations: [
              const PortalDestination('Overview', Icons.dashboard_outlined),
              PortalDestination(
                'Matches',
                Icons.inbox_outlined,
                count: matches.length,
              ),
              PortalDestination(
                'Awaiting Pickup',
                Icons.local_shipping_outlined,
                count: pickup.length,
              ),
              const PortalDestination('History', Icons.history_rounded),

              const PortalDestination(
                'Help Center',
                Icons.support_agent_outlined,
              ),
              const PortalDestination('Profile', Icons.account_circle_outlined),
            ],
            selectedIndex: selectedIndex,
            onSelected: (index) {
              _portalScaffold.currentState?.closeDrawer();
              if (index == 5) {
                openProfile();
              } else {
                setState(() {
                  selectedIndex = index;
                });
                _refreshData();
                if (index == 4) _refreshSupport();
              }
            },
            onClose: () => _portalScaffold.currentState?.closeDrawer(),
            onSignOut: signingOut
                ? null
                : () {
                    _portalScaffold.currentState?.closeDrawer();
                    logOut();
                  },
          ),
          body: SafeArea(
            child: Row(
              children: [
                if (wide) sidebar(matches.length, pickup.length),
                Expanded(
                  child: Column(
                    children: [
                      topBar(partner, wide, matches.length, pickup.length),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(wide ? 30 : 16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1100),
                              child: Stack(
                                children: [
                                  Offstage(
                                    offstage: selectedIndex != 2,
                                    child: TickerMode(
                                      enabled: selectedIndex == 2,
                                      child: pickupPage(pickup),
                                    ),
                                  ),
                                  if (selectedIndex != 2)
                                    currentPage(
                                      matches,
                                      pickup,
                                      history,
                                      matchesError,
                                      matchesLoading,
                                    ),
                                ],
                              ),
                            ),
                          ),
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
  }

  // ============================================================
  // 8. SIDEBAR NAVIGATION
  // ============================================================

  Widget sidebar(int matches, int pickup) {
    return Container(
      width: 245,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 25, 18, 20),
      child: ScrollableFlow(
        intrinsic: false,
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Wrap(
                  children: [
                    Icon(Icons.business_rounded, color: blue, size: 38),
                    SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Partner Portal',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text('Baddel', style: TextStyle(color: grayText)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 35),
                navButton(0, Icons.dashboard_outlined, 'Overview'),
                navButton(1, Icons.inbox_outlined, 'Matches', count: matches),
                navButton(
                  2,
                  Icons.local_shipping_outlined,
                  'Awaiting Pickup',
                  count: pickup,
                ),
                navButton(3, Icons.history, 'History'),

                navButton(4, Icons.support_agent_outlined, 'Help Center'),
                const Divider(),
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    leading: const Icon(Icons.account_circle_outlined),
                    title: const Text('Profile'),
                    onTap: openProfile,
                  ),
                ),
              ],
            ),
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text(
                  'Log Out',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: signingOut ? null : logOut,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget navButton(int index, IconData icon, String title, {int? count}) {
    final selected = selectedIndex == index;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          selected: selected,
          selectedTileColor: const Color(0xFFE0F2FE),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: Icon(icon, color: selected ? darkBlue : grayText),
          title: Text(
            title,
            style: TextStyle(
              color: selected ? darkBlue : grayText,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          trailing: count != null && count > 0
              ? CircleAvatar(
                  radius: 13,
                  backgroundColor: blue,
                  child: Text(
                    '$count',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                )
              : null,
          onTap: () {
            setState(() {
              selectedIndex = index;
            });
            _refreshData();
            if (index == 4) _refreshSupport();
          },
        ),
      ),
    );
  }

  // ============================================================
  // 9. TOP BAR
  // ============================================================

  Widget topBar(
    Map<String, dynamic> partner,
    bool wide,
    int matches,
    int pickup,
  ) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 8, vertical: 12),
      child: Row(
        children: [
          if (!wide)
            IconButton(
              tooltip: 'Open partner navigation',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _portalScaffold.currentState?.openDrawer(),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titles[selectedIndex],
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '$matches matches \u00B7 $pickup awaiting pickup',
                  style: const TextStyle(color: grayText, fontSize: 12),
                ),
              ],
            ),
          ),
          FutureBuilder<List<PartnerRecord>>(
            future: _notificationsFuture,
            builder: (context, snapshot) {
              final unread =
                  snapshot.data
                      ?.where((doc) => doc.data()['isRead'] != true)
                      .length ??
                  0;

              return IconButton(
                tooltip: 'Notifications',
                onPressed: () {
                  setState(() {
                    _notificationsFuture =
                        PartnerDashboardData.loadNotifications();
                  });
                  showNotificationDialog(
                    context,
                    child: SingleChildScrollView(
                      child: notificationsPage(inPopup: true),
                    ),
                  );
                },
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              );
            },
          ),
          if (wide) ...[
            const SizedBox(width: 16),
            InkWell(
              onTap: openProfile,
              child: Wrap(
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFE0F2FE),
                    child: Icon(Icons.person, color: darkBlue),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        value(partner['contactName']),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        value(partner['businessName']),
                        style: const TextStyle(color: grayText, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  // ============================================================
  // 10. PAGE SELECTION
  // ============================================================

  Widget currentPage(
    List<PartnerRecord> matches,
    List<PartnerRecord> pickup,
    List<PartnerRecord> history,
    String? matchesError,
    bool matchesLoading,
  ) {
    switch (selectedIndex) {
      case 1:
        return matchesPage(matches, matchesError, matchesLoading);
      case 2:
        return pickupPage(pickup);
      case 3:
        return historyPage(history);
      case 4:
        return helpCenterPage();
      default:
        return overview(matches, pickup, history, matchesError, matchesLoading);
    }
  }

  // ============================================================
  // 11. OVERVIEW
  // ============================================================

  Widget overview(
    List<PartnerRecord> matches,
    List<PartnerRecord> pickup,
    List<PartnerRecord> history,
    String? matchesError,
    bool matchesLoading,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Your collection activity at a glance',
          style: TextStyle(fontSize: 15, color: grayText),
        ),
        const SizedBox(height: 20),
        ResponsiveMetrics(
          children: [
            statCard('New Matches', matches.length, Icons.inbox_outlined),
            statCard(
              'Awaiting Pickup',
              pickup.length,
              Icons.local_shipping_outlined,
            ),
            statCard('Collected', history.length, Icons.check_circle_outline),
          ],
        ),
        const SizedBox(height: 30),
        sectionTitle('Needs your attention'),
        if (matchesError != null)
          card(Text('Could not load matches: $matchesError')),
        if (matchesLoading) const Center(child: CircularProgressIndicator()),
        if (matches.isEmpty && pickup.isEmpty && !matchesLoading)
          emptyState(
            Icons.check_circle_outline,
            'All caught up!',
            'There are no items needing your attention.',
          ),
        ...matches.map((doc) => availableAttentionCard(doc)),
        ...pickup.map(
          (doc) => card(
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: partnerPhotoThumbnail(
                  doc.data(),
                  Icons.local_shipping_outlined,
                ),
                title: Text(aiFurnitureTitle(doc.data())),
                subtitle: const Text('Accepted - awaiting collection'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => selectedIndex = 2),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget availableAttentionCard(PartnerRecord doc) {
    return card(
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => selectedIndex = 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            partnerPhotoThumbnail(doc.data(), Icons.chair_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    aiFurnitureTitle(doc.data()),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    locationOf(doc.data()),
                    style: const TextStyle(color: grayText, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Available Match',
                    style: TextStyle(
                      color: darkBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: grayText, size: 20),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 12. MATCHES
  // ============================================================

  Widget matchesPage(List<PartnerRecord> matches, String? error, bool loading) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 22),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF7FE),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tips_and_updates_outlined, color: darkBlue, size: 28),
              SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Find your next collection',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 7),
                    Text(
                      'Review available furniture requests below. Accept an item to move it to Awaiting Pickup, or decline it to hide it from your list.',
                      style: TextStyle(color: grayText, height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Text(
          'Available requests (${matches.length})',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        if (error != null) card(Text('Could not load matches: $error')),
        if (matches.isEmpty)
          emptyState(
            Icons.inbox_outlined,
            'No new matches',
            'Available furniture requests will appear here.',
          ),
        ...matches.map((doc) => availableMatchCard(doc)),
      ],
    );
  }

  String aiPercentage(dynamic raw) {
    final number = double.tryParse(raw?.toString() ?? '');

    if (number == null || !number.isFinite || number < 0 || number > 1) {
      return 'Not evaluated';
    }

    return '${(number * 100).toStringAsFixed(1)}%';
  }

  String aiFurnitureTitle(Map<String, dynamic> data) {
    final detected = value(data['detected_type'], '').toLowerCase();

    switch (detected) {
      case 'chair':
        return 'Chair';
      case 'sofa':
        return 'Sofa';
      case 'table':
        return 'Table';
      default:
        return titleOf(data);
    }
  }

  Widget partnerPhotoThumbnail(
    Map<String, dynamic> data,
    IconData fallbackIcon,
  ) {
    final furnitureId = int.tryParse(data['furniture_id']?.toString() ?? '');

    final images = data['images'];

    if (furnitureId != null && furnitureId > 0 && images is List) {
      for (final image in images) {
        if (image is! Map) continue;

        final imageId = int.tryParse(image['image_id']?.toString() ?? '');

        if (imageId == null || imageId <= 0) continue;

        return SizedBox(
          width: 64,
          height: 64,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: _PartnerFurniturePhoto(
              key: ValueKey(
                '${FirebaseAuth.instance.currentUser?.uid}'
                '-thumbnail-$furnitureId-$imageId',
              ),
              furnitureId: furnitureId,
              imageId: imageId,
              compact: true,
            ),
          ),
        );
      }
    }

    return Icon(fallbackIcon, color: blue, size: 28);
  }

  Widget partnerFurniturePhotos(Map<String, dynamic> data) {
    final furnitureId = int.tryParse(data['furniture_id']?.toString() ?? '');

    final rawImages = data['images'];

    if (furnitureId == null || furnitureId <= 0 || rawImages is! List) {
      return const SizedBox.shrink();
    }

    final imageIds = rawImages
        .whereType<Map>()
        .map((image) => int.tryParse(image['image_id']?.toString() ?? ''))
        .whereType<int>()
        .where((id) => id > 0)
        .toSet()
        .toList();

    if (imageIds.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Furniture Photos',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: darkBlue,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: imageIds.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final imageId = imageIds[index];

              return _PartnerFurniturePhoto(
                key: ValueKey(
                  '${FirebaseAuth.instance.currentUser?.uid}'
                  '-$furnitureId-$imageId',
                ),
                furnitureId: furnitureId,
                imageId: imageId,
              );
            },
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  String estimatedReward(Map<String, dynamic> data) {
    final minimum = int.tryParse(data['estimated_points_min'].toString());

    final maximum = int.tryParse(data['estimated_points_max'].toString());

    if (minimum == null ||
        maximum == null ||
        minimum <= 0 ||
        maximum < minimum) {
      return 'Awaiting assessment';
    }

    return '$minimum - $maximum points';
  }

  Map<String, int> rewardQualityPoints(Map<String, dynamic> data) {
    final minimum = int.tryParse(data['estimated_points_min'].toString());

    final maximum = int.tryParse(data['estimated_points_max'].toString());

    if (minimum == null ||
        maximum == null ||
        minimum <= 0 ||
        maximum < minimum ||
        maximum > 2147483647 ||
        (minimum + maximum).isOdd) {
      return <String, int>{};
    }

    return {
      'poor': minimum,
      'average': (minimum + maximum) ~/ 2,
      'good': maximum,
    };
  }

  Widget partnerRewardBreakdown(
    Map<String, dynamic> data, {
    String? selectedQuality,
  }) {
    final points = rewardQualityPoints(data);

    if (points.isEmpty) {
      return const Text(
        'Reward estimate awaiting assessment.',
        style: TextStyle(color: grayText),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: blue.withAlpha(10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: blue.withAlpha(45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Estimated User Reward',
            style: TextStyle(
              color: darkBlue,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 300 ? 3 : 1;
              final cardWidth = (width - (columns - 1) * 8) / columns;

              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final grade in ['poor', 'average', 'good'])
                    Container(
                      width: cardWidth,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: selectedQuality == grade
                            ? blue.withAlpha(35)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selectedQuality == grade
                              ? blue
                              : blue.withAlpha(35),
                          width: selectedQuality == grade ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            grade[0].toUpperCase() + grade.substring(1),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: darkBlue,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            points[grade].toString(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: darkBlue,
                            ),
                          ),
                          const Text(
                            'points',
                            style: TextStyle(color: grayText, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (selectedQuality != null &&
              points.containsKey(selectedQuality)) ...[
            const SizedBox(height: 14),
            Text(
              'Recommended reward: ${points[selectedQuality]} points',
              style: const TextStyle(
                color: darkBlue,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Text(
            'Points are awarded to the furniture owner after admin verification.',
            style: TextStyle(color: grayText, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Future<Map<String, String>?> showCollectionInspection(
    Map<String, dynamic> data,
  ) async {
    String? quality;
    String notes = '';

    final points = rewardQualityPoints(data);

    return showDialog<Map<String, String>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, updateDialog) {
            final valid = quality != null && notes.trim().length <= 1000;

            return AlertDialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: const Text(
                'Furniture Inspection',
                style: TextStyle(color: darkBlue, fontWeight: FontWeight.bold),
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        aiFurnitureTitle(data),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: darkBlue,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Confirm the furniture quality after collection.',
                        style: TextStyle(color: grayText),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Furniture Quality',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: darkBlue,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final grade in ['poor', 'average', 'good'])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              updateDialog(() {
                                quality = grade;
                              });
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: quality == grade
                                    ? blue.withAlpha(25)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: quality == grade
                                      ? blue
                                      : Colors.grey.shade300,
                                  width: quality == grade ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    quality == grade
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                    color: quality == grade ? blue : grayText,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          grade[0].toUpperCase() +
                                              grade.substring(1),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: darkBlue,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          grade == 'poor'
                                              ? 'Lowest acceptable quality'
                                              : grade == 'average'
                                              ? 'Moderate quality'
                                              : 'Best quality',
                                          style: const TextStyle(
                                            color: grayText,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (points.containsKey(grade))
                                    Text(
                                      '${points[grade]} pts',
                                      style: const TextStyle(
                                        color: darkBlue,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (quality != null && points.containsKey(quality)) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: blue.withAlpha(15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Recommended User Reward',
                                style: TextStyle(
                                  color: darkBlue,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${points[quality]} points',
                                style: const TextStyle(
                                  color: darkBlue,
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'The furniture owner will receive '
                                '${points[quality]} points if the admin '
                                'approves the selected quality.',
                                style: const TextStyle(
                                  color: grayText,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      TextField(
                        maxLength: 1000,
                        maxLines: 3,
                        onChanged: (value) {
                          updateDialog(() {
                            notes = value;
                          });
                        },
                        decoration: InputDecoration(
                          labelText: 'Inspection Notes (Optional)',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: grayText),
                  ),
                ),
                ElevatedButton(
                  onPressed: !valid
                      ? null
                      : () {
                          Navigator.pop(dialogContext, <String, String>{
                            'quality': quality!,
                            'notes': notes.trim(),
                          });
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                  ),
                  child: const Text('Submit Inspection'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget partnerAiDetails(Map<String, dynamic> data) {
    final originalCondition = value(data['original_ai_condition'], '');
    final effectiveCondition = value(data['ai_condition'], '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'AI Assessment',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: darkBlue,
          ),
        ),
        const SizedBox(height: 12),
        detail('Furniture Category', aiFurnitureTitle(data)),
        detail('Category Confidence', aiPercentage(data['confidence'])),
        detail('Quantity', value(data['quantity'], 'Not evaluated')),
        detail(
          'Condition',
          value(
            data['ai_condition'] ?? data['original_ai_condition'],
            'Not evaluated',
          ),
        ),
        if (originalCondition.isNotEmpty &&
            effectiveCondition.isNotEmpty &&
            originalCondition != effectiveCondition)
          detail('Original AI Condition', originalCondition),
        detail(
          'Damage Evidence Score',
          aiPercentage(data['damage_evidence_score']),
        ),
        if (value(data['detected_type'], '').toLowerCase() == 'sofa')
          detail(
            'Estimated Sofa Seats',
            value(data['sofa_seats_estimate'], 'Not evaluated'),
          ),
        if (value(data['damage_description'], '').trim().isNotEmpty)
          detail('Damage Description', value(data['damage_description'])),
        const SizedBox(height: 12),
        detail('Estimated Reward', estimatedReward(data)),
        if (data['partner_quality'] != null)
          detail('Inspected Quality', value(data['partner_quality'])),
        if (data['partner_inspection_notes'] != null)
          detail('Inspection Notes', value(data['partner_inspection_notes'])),
        if (data['admin_quality'] != null)
          detail('Verified Quality', value(data['admin_quality'])),
      ],
    );
  }

  Widget availableMatchCard(PartnerRecord doc) {
    final data = doc.data();
    final busy = busyItems.contains(doc.id);

    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.chair_outlined, color: blue, size: 35),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      aiFurnitureTitle(data),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      locationOf(data),
                      style: const TextStyle(color: grayText),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 30),
          partnerFurniturePhotos(data),
          partnerAiDetails(data),
          const SizedBox(height: 12),
          const Text(
            'Available for partner matching',
            style: TextStyle(color: darkBlue),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => declineItem(doc.id),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: busy ? null : () => acceptItem(doc.id, data),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(busy ? 'Processing...' : 'Accept'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 13. AWAITING PICKUP
  //
  // Accepted items remain here until Mark as Collected.
  // ============================================================

  Widget pickupPage(List<PartnerRecord> pickup) {
    if (pickup.isEmpty) {
      return emptyState(
        Icons.local_shipping_outlined,
        'No items awaiting pickup',
        'Items you accept will stay here '
            'until you confirm collection.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle('Accepted Items Awaiting Pickup'),
        ...pickup.map(
          (doc) => KeyedSubtree(key: ValueKey(doc.id), child: pickupCard(doc)),
        ),
      ],
    );
  }

  Widget pickupCard(PartnerRecord doc) {
    final assignment = doc.data();
    final submission = assignment;
    final address = [
      value(submission['street'], ''),
      value(submission['building'], ''),
      value(submission['district'], ''),
      value(submission['city'], ''),
    ].where((part) => part.isNotEmpty).join(', ');

    final busy = busyItems.contains(doc.id);

    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.chair_outlined, color: blue, size: 35),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  aiFurnitureTitle(submission),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                status(assignment).toUpperCase(),
                style: const TextStyle(
                  color: darkBlue,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const Divider(height: 30),
          const Row(
            children: [
              Icon(Icons.person_outline, color: darkBlue),
              SizedBox(width: 8),
              Text(
                'Customer Details',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: darkBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          detail(
            'Full Name',
            value(submission['customer_name'], 'Not available'),
          ),
          detail(
            'Phone Number',
            value(submission['customer_phone'], 'Not available'),
          ),
          const Divider(height: 30),
          detail(
            'Status',
            status(assignment) == 'scheduled' ? 'Scheduled' : 'Awaiting Pickup',
          ),
          if (assignment['scheduled_at'] != null)
            detail(
              'Scheduled Pickup',
              dateOf(assignment['scheduled_at'], includeTime: true),
            ),
          detail(
            'Pickup Address',
            address.isEmpty
                ? value(submission['collection_address'], 'Address unavailable')
                : address,
          ),
          detail(
            'Instructions',
            value(submission['instructions'], 'No special instructions'),
          ),
          const Divider(height: 30),
          partnerFurniturePhotos(submission),
          partnerAiDetails(submission),
          partnerRewardBreakdown(submission),
          detail('Requested On', dateOf(assignment['createdAt'])),
          const SizedBox(height: 14),
          const Text(
            'This item will remain here until '
            'you confirm it has been collected.',
            style: TextStyle(color: grayText, fontSize: 12),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: busy ? null : () => collectItem(doc.id, assignment),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(
                busy
                    ? 'Updating...'
                    : status(assignment) == 'accepted'
                    ? 'Schedule Pickup'
                    : 'Mark as Collected',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 14. COLLECTION HISTORY
  // ============================================================

  Widget historyPage(List<PartnerRecord> history) {
    if (history.isEmpty) {
      return emptyState(
        Icons.history,
        'No history yet',
        'Items you mark as collected will appear here.',
      );
    }

    final sorted = [...history];

    sorted.sort((a, b) {
      final first = a.data()['updatedAt'];
      final second = b.data()['updatedAt'];

      if (first is String && second is String) {
        return second.compareTo(first);
      }

      return 0;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle('Collected Items'),
        ...sorted.map((doc) => historyCard(doc)),
      ],
    );
  }

  Widget historyCard(PartnerRecord doc) {
    final assignment = doc.data();
    final submission = assignment;
    return card(
      Row(
        children: [
          const CircleAvatar(
            backgroundColor: Color(0xFFECFDF5),
            child: Icon(Icons.check, color: Colors.green),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  aiFurnitureTitle(submission),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(locationOf(submission)),
                const SizedBox(height: 12),
                partnerFurniturePhotos(submission),
                partnerAiDetails(submission),
                Text(
                  dateOf(assignment['updatedAt']),
                  style: const TextStyle(color: grayText, fontSize: 12),
                ),
              ],
            ),
          ),
          const Text(
            'COLLECTED',
            style: TextStyle(
              color: Colors.green,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 15. NOTIFICATIONS
  // ============================================================

  Widget notificationsPage({bool inPopup = false}) {
    return StatefulBuilder(
      builder: (context, refreshPopup) {
        return FutureBuilder<List<PartnerRecord>>(
          future: _notificationsFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return card(
                Text(
                  'Could not load notifications: '
                  '${snapshot.error}',
                ),
              );
            }

            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snapshot.data!.toList();

            docs.sort((a, b) {
              final first = a.data()['createdAt'];
              final second = b.data()['createdAt'];

              if (first is String && second is String) {
                return second.compareTo(first);
              }

              return 0;
            });

            if (docs.isEmpty) {
              return emptyState(
                Icons.notifications_none_outlined,
                'No notifications yet',
                'Updates about your account will appear here.',
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  color: const Color(0xFFF5F8FA),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        '${docs.where((doc) => doc.data()['isRead'] != true).length} unread',
                        style: const TextStyle(color: grayText, fontSize: 13),
                      ),
                      TextButton(
                        onPressed:
                            docs.any((doc) => doc.data()['isRead'] != true)
                            ? () async {
                                try {
                                  await NotificationService.markAllAsRead();

                                  if (!mounted) return;

                                  setState(() {
                                    _notificationsFuture =
                                        PartnerDashboardData.loadNotifications();
                                  });

                                  if (context.mounted) {
                                    refreshPopup(() {});
                                  }
                                } catch (error) {
                                  if (mounted) {
                                    message(
                                      'Could not update notifications: $error',
                                    );
                                  }
                                }
                              }
                            : null,
                        style: TextButton.styleFrom(foregroundColor: darkBlue),
                        child: const Text('Mark all as read'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ...docs.map((doc) {
                  final data = doc.data();
                  final unread = data['isRead'] != true;
                  final type = value(data['type'], '');

                  IconData icon = Icons.notifications_outlined;

                  if (type.contains('support')) {
                    icon = Icons.support_agent_outlined;
                  } else if (type.contains('profile')) {
                    icon = Icons.manage_accounts_outlined;
                  } else if (type.contains('pickup')) {
                    icon = Icons.local_shipping_outlined;
                  } else if (type.contains('match') ||
                      type.contains('assignment')) {
                    icon = Icons.inventory_2_outlined;
                  } else if (type.contains('collection')) {
                    icon = Icons.check_circle_outline;
                  }

                  return NotificationEntry(
                    title: value(data['title'], 'Baddel Update').replaceAll(
                      'Partner Change Request',
                      'Profile Change Request',
                    ),
                    message: value(data['message'], '')
                        .replaceAll(
                          RegExp(r'\s*\(ID:\s*\d+\)', caseSensitive: false),
                          '',
                        )
                        .replaceAll(RegExp(r'\s+#\d+\b'), ''),
                    date: dateOf(data['createdAt'], includeTime: true),
                    icon: icon,
                    unread: unread,
                    color: darkBlue,
                    onTap: () async {
                      if (inPopup) {
                        Navigator.of(context).pop();
                      }

                      await openPartnerNotification(doc.id, data);

                      if (!inPopup && context.mounted) {
                        refreshPopup(() {});
                      }
                    },
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // 16. HELP CENTER
  // ============================================================

  Widget helpCenterPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle('Help Center'),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.support_agent_outlined, size: 40, color: blue),
              const SizedBox(height: 12),
              const Text(
                'Need help?',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Contact the Baddel admin team '
                'about your account, collections, '
                'or any issue.',
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: openSupportDialog,
                icon: const Icon(Icons.send_outlined),
                label: const Text('Contact Baddel Admin'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        sectionTitle('Support History'),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _supportFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return card(Text('Could not load support: ${snapshot.error}'));
            }
            if (snapshot.connectionState == ConnectionState.waiting ||
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs = snapshot.data!;

            if (docs.isEmpty) {
              return emptyState(
                Icons.forum_outlined,
                'No support requests',
                'Your conversations with the admin will appear here.',
              );
            }

            return Column(
              children: docs.map((doc) {
                final data = doc;
                final reply = value(data['admin_response'], '');
                final isHighlighted =
                    highlightedSupportRequestId ==
                    data['support_id'].toString();
                final rawMessage = value(data['message'], '')
                    .replaceAll(
                      RegExp(r'\s*\(ID:\s*\d+\)', caseSensitive: false),
                      '',
                    )
                    .replaceAll(RegExp(r'\s+#\d+\b'), '');
                final categoryMatch = RegExp(r'^Category: ([^\n]+)\n\n')
                    .firstMatch(rawMessage);
                final category = categoryMatch?.group(1) ?? 'Uncategorized';
                final body = categoryMatch == null
                    ? rawMessage
                    : rawMessage.substring(categoryMatch.end);

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isHighlighted
                        ? const Color(0xFFE0F2FE)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isHighlighted ? blue : border,
                      width: isHighlighted ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.support_agent_outlined, color: blue),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              value(data['subject']),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          Text(
                            status(data).toUpperCase(),
                            style: const TextStyle(
                              color: darkBlue,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      detail('Category', category),
                      const SizedBox(height: 8),
                      Text(body),
                      const SizedBox(height: 8),
                      Text(
                        dateOf(data['created_at'], includeTime: true),
                        style: const TextStyle(color: grayText, fontSize: 12),
                      ),
                      if (reply.isNotEmpty) ...[
                        const Divider(height: 26),
                        const Text(
                          'Admin Response',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: darkBlue,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(reply),
                      ],
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  // ============================================================
  // 17. CONTACT ADMIN
  // ============================================================

  Future<void> openSupportDialog() async {
    final subjectController = TextEditingController();
    final messageController = TextEditingController();

    bool sending = false;

    String selectedCategory = 'General Inquiry';

    const categories = [
      'General Inquiry',
      'Collection Request',
      'Furniture Matches',
      'Account and Profile',
      'Commission and Payment',
      'Technical Issue',
      'Other',
    ];

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, updateDialog) {
            Future<void> send() async {
              if (sending) return;

              final subject = subjectController.text.trim();
              final text = messageController.text.trim();

              if (subject.isEmpty ||
                  text.isEmpty ||
                  subject.length > 120 ||
                  ('Category: $selectedCategory\n\n$text').length > 2000) {
                message(
                  'Enter a subject and message '
                  'within the allowed lengths.',
                );
                return;
              }

              updateDialog(() {
                sending = true;
              });

              try {
                await SupportService.submitRequest(
                  subject: subject,
                  message: 'Category: $selectedCategory\n\n$text',
                );
                _refreshSupport();

                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }

                message('Message sent to Baddel Admin.');
              } catch (error) {
                message('Could not send message: $error');

                if (dialogContext.mounted) {
                  updateDialog(() {
                    sending = false;
                  });
                }
              }
            }

            return AlertDialog(
              title: const Text('Contact Baddel Admin'),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selectedCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Support Category',
                          border: OutlineInputBorder(),
                        ),
                        items: categories.map((category) {
                          return DropdownMenuItem<String>(
                            value: category,
                            child: Text(category),
                          );
                        }).toList(),
                        onChanged: sending
                            ? null
                            : (category) {
                                if (category != null) {
                                  updateDialog(() {
                                    selectedCategory = category;
                                  });
                                }
                              },
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: subjectController,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          labelText: 'Subject',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: messageController,
                        maxLines: 5,
                        maxLength: 2000,
                        decoration: const InputDecoration(
                          labelText: 'How can we help?',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: sending
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: sending ? null : send,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: blue,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(sending ? 'Sending...' : 'Send'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      subjectController.dispose();
      messageController.dispose();
    }
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'partner');
}

class PartnerDashboardData {
  static Future<List<PartnerRecord>> loadCollections() async =>
      (await PartnerService.getCollections())
          .map(
            (m) => PartnerRecord(m['request_id'].toString(), {
              ...m,
              'title': m['furniture_title'],
              'condition': m['ai_condition'],
              'createdAt': m['created_at'],
              'updatedAt': m['collected_at'] ?? m['updated_at'],
            }),
          )
          .toList();
  static Future<List<PartnerRecord>> loadMatches() async =>
      (await PartnerService.getMatches())
          .map(
            (m) => PartnerRecord(m['match_id'].toString(), {
              ...m,
              'condition': m['ai_condition'],
            }),
          )
          .toList();
  static Future<List<PartnerRecord>> loadNotifications() async =>
      (await NotificationService.getNotifications())
          .map(
            (m) => PartnerRecord(m['notification_id'].toString(), {
              ...m,
              'isRead': m['is_read'],
              'type': m['notification_type'],
              'createdAt': m['created_at'],
              'supportRequestId': m['support_request_id'],
            }),
          )
          .toList();
}

class PartnerRecord {
  final String id;
  final Map<String, dynamic> _data;
  const PartnerRecord(this.id, this._data);
  Map<String, dynamic> data() => _data;
}

class _PartnerFurniturePhoto extends StatefulWidget {
  final int furnitureId;
  final int imageId;
  final bool compact;

  const _PartnerFurniturePhoto({
    super.key,
    required this.furnitureId,
    required this.imageId,
    this.compact = false,
  });

  @override
  State<_PartnerFurniturePhoto> createState() => _PartnerFurniturePhotoState();
}

class _PartnerFurniturePhotoState extends State<_PartnerFurniturePhoto> {
  late Future<Uint8List> _photo;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }

  void _loadPhoto() {
    _photo = AssessmentService.getPartnerPhoto(
      furnitureId: widget.furnitureId,
      imageId: widget.imageId,
    );
  }

  @override
  void didUpdateWidget(covariant _PartnerFurniturePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.furnitureId != widget.furnitureId ||
        oldWidget.imageId != widget.imageId) {
      _loadPhoto();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.compact ? 64 : 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FutureBuilder<Uint8List>(
          future: _photo,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError || !snapshot.hasData) {
              if (widget.compact) {
                return const Center(
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    color: Colors.grey,
                  ),
                );
              }
              return Container(
                color: Colors.grey.shade100,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.image_not_supported_outlined,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Photo unavailable',
                      style: TextStyle(fontSize: 12),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(_loadPhoto);
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              );
            }

            final bytes = snapshot.data!;

            return InkWell(
              onTap: () {
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) {
                    return Dialog(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: IconButton(
                              onPressed: () => Navigator.pop(dialogContext),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                          Flexible(
                            child: InteractiveViewer(
                              minScale: 1,
                              maxScale: 4,
                              child: Image.memory(bytes, fit: BoxFit.contain),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              child: Image.memory(
                bytes,
                width: widget.compact ? 64 : 180,
                height: widget.compact ? 64 : 150,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) {
                  return const Center(child: Text('Photo unavailable'));
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
