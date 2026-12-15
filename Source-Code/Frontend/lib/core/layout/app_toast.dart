import 'dart:async';

import 'package:flutter/material.dart';

class AppToast {
  AppToast._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }

  static void show(
    BuildContext context,
    SnackBar snackBar, {
    String portal = 'user',
  }) {
    if (!context.mounted) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);

    if (overlay == null) return;

    dismiss();

    final background = switch (portal) {
      'admin' => const Color(0xFF1F2937),
      'partner' => const Color(0xFFE0F2FE),
      _ => const Color(0xFFEAF8F1),
    };

    final foreground = switch (portal) {
      'admin' => Colors.white,
      'partner' => const Color(0xFF0369A1),
      _ => const Color(0xFF244B3B),
    };

    _entry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.paddingOf(context).top + 20,
        right: 20,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 40)
                .clamp(0.0, 380.0)
                .toDouble(),
          ),
          child: Material(
            color: background,
            elevation: 6,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(16),
            child: Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    Icon(
                      (portal == 'admin' &&
                              snackBar.content is Text &&
                              ((snackBar.content as Text).data ?? '')
                                  .trim()
                                  .toLowerCase()
                                  .contains(
                                    RegExp(
                                      r'(successfully|marked as in progress)\.$',
                                    ),
                                  ))
                          ? Icons.check_circle_outline_rounded
                          : Icons.info_outline_rounded,
                      color: foreground,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DefaultTextStyle(
                        style: TextStyle(
                          color: foreground,
                          fontSize: 14,
                          height: 1.5,
                        ),
                        child: snackBar.content,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: dismiss,
                      icon: Icon(
                        Icons.close_rounded,
                        color: foreground,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    overlay.insert(_entry!);

    _timer = Timer(snackBar.duration, dismiss);
  }
}
