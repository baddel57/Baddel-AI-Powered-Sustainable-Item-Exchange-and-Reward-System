import 'dart:math' as math;

import 'package:flutter/material.dart';

class PortalDestination {
  const PortalDestination(this.label, this.icon, {this.count = 0});
  final String label;
  final IconData icon;
  final int count;
}

/// Compact portal navigation. The page stays underneath the drawer, long labels
/// wrap, and all destinations remain reachable in short/landscape windows.
class PortalDrawer extends StatelessWidget {
  const PortalDrawer({
    super.key,
    required this.title,
    required this.account,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    required this.onClose,
    required this.onSignOut,
    this.dark = false,
  });
  final String title, account;
  final List<PortalDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onClose;
  final VoidCallback? onSignOut;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : const Color(0xFF1F2937);
    final muted = dark ? Colors.white70 : const Color(0xFF64748B);
    final accent = dark ? const Color(0xFFBFE5D1) : const Color(0xFF0369A1);
    final short = MediaQuery.sizeOf(context).height < 500;
    return Drawer(
      width: math.min(340, MediaQuery.sizeOf(context).width * .88),
      backgroundColor: dark ? const Color(0xFF1F2937) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            if (short)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: foreground,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (account.isNotEmpty)
                            Text(
                              account,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close navigation',
                      onPressed: onClose,
                      icon: Icon(Icons.close_rounded, color: muted),
                    ),
                  ],
                ),
              ),
            if (!short)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: dark
                                ? Colors.white.withValues(alpha: .10)
                                : const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            dark
                                ? Icons.admin_panel_settings_outlined
                                : Icons.business_outlined,
                            color: accent,
                            size: 23,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Close navigation',
                          onPressed: onClose,
                          icon: Icon(Icons.close_rounded, color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (account.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        account,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            Divider(
              height: 1,
              color: dark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
            Expanded(
              child: ListView.separated(
                key: const PageStorageKey('portal-drawer-destinations'),
                padding: const EdgeInsets.all(12),
                itemCount: destinations.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final item = destinations[index];
                  final selected = index == selectedIndex;
                  return Semantics(
                    selected: selected,
                    button: true,
                    child: Material(
                      color: selected
                          ? (dark
                                ? const Color(0xFF374151)
                                : const Color(0xFFE0F2FE))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onSelected(index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 52),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  item.icon,
                                  size: 22,
                                  color: selected ? accent : muted,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: selected ? foreground : muted,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (item.count > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: dark
                                          ? Colors.white12
                                          : const Color(0xFFBAE6FD),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      item.count > 99 ? '99+' : '${item.count}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: foreground,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                if (selected) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: accent,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Divider(
              height: 1,
              color: dark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: dark
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFDC2626),
                    minimumSize: const Size(48, 48),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 21),
                  label: const Text('Log Out'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
