import '../core/layout/app_toast.dart';
import '../core/layout/notification_dialog.dart';
import 'collection_requests_screen.dart';
import 'rewards_screen.dart';
import 'help_support_screen.dart';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/services/notification_service.dart';
import '../core/services/assessment_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    this.embedded = false,
    this.onDestination,
    this.parentContext,
  });

  final void Function(Future<void> Function())? onDestination;
  final BuildContext? parentContext;

  final bool embedded;

  static Future<void> show(BuildContext context) async {
    final destination = ValueNotifier<Future<void> Function()?>(null);

    await showNotificationDialog(
      context,
      color: const Color(0xFF2F6B52),
      child: NotificationsScreen(
        embedded: true,
        onDestination: (action) {
          destination.value = action;
        },
        parentContext: context,
      ),
    );

    final action = destination.value;
    destination.dispose();

    if (context.mounted && action != null) {
      await action();
    }
  }

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool get embedded => widget.embedded;

  late Future<List<Map<String, dynamic>>> _notifications;

  @override
  void initState() {
    super.initState();
    _notifications = NotificationService.getNotifications();
  }

  void refreshNotifications() {
    if (!mounted) return;

    setState(() {
      _notifications = NotificationService.getNotifications();
    });
  }

  static const Color green = Color(0xFF79C9A3);
  static const Color darkGreen = Color(0xFF2F6B52);
  static const Color background = Color(0xFFF8FAF9);
  static const Color darkText = Color(0xFF1A1D1F);
  static const Color grayText = Color(0xFF6B7280);

  IconData notificationIcon(String type) {
    switch (type) {
      case 'accepted':
        return Icons.check_circle_outline_rounded;
      case 'rejected':
      case 'declined':
        return Icons.cancel_outlined;
      case 'collected':
        return Icons.card_giftcard_rounded;
      case 'support_submitted':
      case 'support_reply':
        return Icons.support_agent_rounded;
      default:
        return Icons.local_shipping_outlined;
    }
  }

  Color notificationColor(String type) {
    switch (type) {
      case 'accepted':
      case 'collected':
        return const Color(0xFF21865A);
      case 'rejected':
      case 'declined':
        return const Color(0xFFD84C4C);
      case 'support_submitted':
      case 'support_reply':
        return darkGreen;
      default:
        return const Color(0xFFBD820C);
    }
  }

  String formatDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (date == null) return 'Not available';
    final difference = DateTime.now().difference(date);

    if (difference.inMinutes < 1) return 'Just now';

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} min ago';
    }

    if (difference.inHours < 24) {
      return difference.inHours == 1
          ? '1 hour ago'
          : '${difference.inHours} hours ago';
    }

    return '${date.day}/${date.month}/${date.year}';
  }

  Future<void> markAsRead(int notificationId) async {
    await NotificationService.markAsRead(notificationId);
    refreshNotifications();
  }

  Future<void> markAllAsRead() async {
    await NotificationService.markAllAsRead();
    refreshNotifications();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Please log in first.')));
    }

    return Scaffold(
      backgroundColor: embedded ? const Color(0xFFF8FAFC) : background,
      appBar: embedded
          ? null
          : AppBar(
              backgroundColor: background,
              elevation: 0,
              surfaceTintColor: background,
              title: const Text(
                'Notifications',
                style: TextStyle(color: darkText, fontWeight: FontWeight.bold),
              ),
              leading: IconButton(
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: darkText,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _notifications,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text(
                    'Could not load notifications.\n'
                    'Please check your connection and try again.',
                    textAlign: TextAlign.center,
                  ),
                );
              }

              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: green),
                );
              }

              final notifications = snapshot.data!;
              if (notifications.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.notifications_none_rounded,
                          size: 76,
                          color: green,
                        ),
                        SizedBox(height: 18),
                        Text(
                          'No notifications yet',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                            color: darkText,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Updates about your collection requests '
                          'and support messages will appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: grayText, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final unreadCount = notifications
                  .where((doc) => doc['is_read'] != true)
                  .length;

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$unreadCount unread',
                          style: const TextStyle(color: grayText, fontSize: 14),
                        ),

                        TextButton(
                          onPressed: unreadCount == 0
                              ? null
                              : () async {
                                  try {
                                    await markAllAsRead();
                                  } catch (error) {
                                    if (!context.mounted) {
                                      return;
                                    }

                                    _showPortalToast(
                                      context,
                                      SnackBar(
                                        content: Text(
                                          'Could not update notifications: $error',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: const Text(
                            'Mark all as read',
                            style: TextStyle(color: darkGreen),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: notifications.length,
                      itemBuilder: (context, index) {
                        final data = notifications[index];

                        final type =
                            data['notification_type']?.toString() ?? 'pending';

                        final title =
                            data['title']?.toString() ?? 'Notification';

                        final message = (data['message']?.toString() ?? '')
                            .replaceAll(
                              RegExp(r'\s*\(ID:\s*\d+\)', caseSensitive: false),
                              '',
                            )
                            .replaceAll(RegExp(r'\s+#\d+\b'), '');

                        final isRead = data['is_read'] == true;

                        final color = notificationColor(type);

                        final supportRequestId =
                            data['support_request_id']?.toString() ?? '';

                        return NotificationEntry(
                          title: title,
                          message: message,
                          date: formatDate(data['created_at']),
                          icon: notificationIcon(type),
                          color: color,
                          unread: !isRead,
                          onTap: () async {
                            final navigator = Navigator.of(context);
                            final targetContext =
                                widget.parentContext ?? this.context;

                            try {
                              if (!isRead) {
                                await NotificationService.markAsRead(
                                  int.parse(data['notification_id'].toString()),
                                );
                              }

                              if (!mounted || !context.mounted) return;

                              Future<void> openDestination() async {
                                if (!targetContext.mounted) return;

                                if (type.contains('support') ||
                                    supportRequestId.isNotEmpty) {
                                  await Navigator.of(targetContext).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => HelpSupportScreen(
                                        highlightedSupportRequestId:
                                            supportRequestId.isEmpty
                                            ? null
                                            : supportRequestId,
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                final collectionId = int.tryParse(
                                  data['collection_request_id']?.toString() ??
                                      '',
                                );

                                if (collectionId != null && collectionId > 0) {
                                  await Navigator.of(targetContext).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CollectionRequestsScreen(
                                        initialCollectionId: collectionId,
                                      ),
                                    ),
                                  );
                                  return;
                                }

                                final reviewId = int.tryParse(
                                  data['assessment_review_id']?.toString() ??
                                      '',
                                );

                                if (reviewId != null && reviewId > 0) {
                                  final review =
                                      await AssessmentService.getUserReview(
                                        reviewId,
                                      );

                                  final furnitureId = int.tryParse(
                                    review['furniture_id']?.toString() ?? '',
                                  );

                                  if (furnitureId == null || furnitureId <= 0) {
                                    throw StateError(
                                      'Invalid furniture reference.',
                                    );
                                  }

                                  if (!targetContext.mounted) return;

                                  await Navigator.of(targetContext).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => CollectionRequestsScreen(
                                        initialFurnitureId: furnitureId,
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                if (type.contains('reward') ||
                                    type.contains('voucher') ||
                                    type.contains('points')) {
                                  await Navigator.of(targetContext).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const RewardsScreen(),
                                    ),
                                  );
                                  return;
                                }

                                await showDialog<void>(
                                  context: targetContext,
                                  builder: (dialogContext) => AlertDialog(
                                    backgroundColor: Colors.white,
                                    surfaceTintColor: Colors.transparent,
                                    title: Text(title),
                                    content: Text(message),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogContext),
                                        child: const Text(
                                          'Close',
                                          style: TextStyle(color: darkGreen),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              Future<void> safeDestination() async {
                                try {
                                  await openDestination();
                                } catch (_) {
                                  if (targetContext.mounted) {
                                    _showPortalToast(
                                      targetContext,
                                      const SnackBar(
                                        content: Text(
                                          'Could not open this item. Please try again.',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              }

                              if (embedded && widget.onDestination != null) {
                                widget.onDestination!(safeDestination);
                                navigator.pop();
                              } else {
                                refreshNotifications();
                                await safeDestination();
                              }
                            } catch (_) {
                              if (!context.mounted) return;
                              _showPortalToast(
                                context,
                                const SnackBar(
                                  content: Text(
                                    'Could not update this notification.',
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

void _showPortalToast(BuildContext context, SnackBar snackBar) {
  AppToast.show(context, snackBar, portal: 'user');
}
