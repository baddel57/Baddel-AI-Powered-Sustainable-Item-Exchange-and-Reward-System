import 'package:flutter/material.dart';

Future<void> showNotificationDialog(
  BuildContext context, {
  required Widget child,
  String title = 'Notifications',
  Color color = const Color(0xFF2563EB),
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    clipBehavior: Clip.antiAlias,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    title: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(Icons.notifications_outlined, color: color, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
    contentPadding: EdgeInsets.zero,
    content: SizedBox(
      width: 520,
      height: MediaQuery.sizeOf(context).height * .55,
      child: ColoredBox(
        color: const Color(0xFFF8FAFC),
        child: ScrollConfiguration(
          behavior: const MaterialScrollBehavior().copyWith(scrollbars: false),
          child: child,
        ),
      ),
    ),
    actionsPadding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
    actions: [
      TextButton(
        style: TextButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(72, 44),
        ),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  ),
);

class NotificationEntry extends StatelessWidget {
  const NotificationEntry({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    required this.onTap,
    this.date = '',
    this.unread = false,
    this.color = const Color(0xFF2563EB),
  });
  final String title, message, date;
  final IconData icon;
  final VoidCallback onTap;
  final bool unread;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: unread ? color.withValues(alpha: .045) : Colors.white,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  if (message.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (date.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      date,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (unread)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 6),
                child: Icon(Icons.circle, size: 7, color: color),
              ),
          ],
        ),
      ),
    ),
  );
}
