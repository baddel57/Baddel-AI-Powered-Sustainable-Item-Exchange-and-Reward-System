import 'package:flutter/material.dart';

class BaddelScrollBehavior extends MaterialScrollBehavior {
  const BaddelScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

abstract final class AppTheme {
  static ThemeData get light => ThemeData(
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: BaddelPageTransition(),
        TargetPlatform.iOS: BaddelPageTransition(),
        TargetPlatform.windows: BaddelPageTransition(),
        TargetPlatform.macOS: BaddelPageTransition(),
        TargetPlatform.linux: BaddelPageTransition(),
        TargetPlatform.fuchsia: BaddelPageTransition(),
      },
    ),
    extensions: const [],
    scrollbarTheme: const ScrollbarThemeData(
      thumbVisibility: WidgetStatePropertyAll(false),
      trackVisibility: WidgetStatePropertyAll(false),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFFF0F8F4),
      contentTextStyle: const TextStyle(
        color: Color(0xFF244B3B),
        fontSize: 14,
        height: 1.5,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFBBDDCB)),
      ),
      elevation: 3,
      showCloseIcon: true,
      closeIconColor: const Color(0xFF244B3B),
    ),
  );
}

class BaddelPageTransition extends PageTransitionsBuilder {
  const BaddelPageTransition();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(opacity: animation, child: child);
  }
}
