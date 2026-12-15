import 'package:flutter/material.dart';

abstract final class AppLayout {
  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 600;
  static double gutter(BuildContext context) => compact(context) ? 16 : 28;
  static double pageWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 900 ? 680 : 800;
}

/// Detail fields stack before labels can squeeze their values on narrow screens.
class ResponsiveDetail extends StatelessWidget {
  const ResponsiveDetail({super.key, required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final caption = Text(
        label,
        style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
      );
      final content = SelectableText(
        value,
        style: const TextStyle(fontWeight: FontWeight.w600, height: 1.5),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: constraints.maxWidth < 440
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [caption, const SizedBox(height: 4), content],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 160, child: caption),
                  Expanded(child: content),
                ],
              ),
      );
    },
  );
}

/// A centered full-height flow that remains scrollable in landscape/with large text.
class ScrollableFlow extends StatelessWidget {
  const ScrollableFlow({
    super.key,
    required this.child,
    this.padding,
    this.intrinsic = true,
  });
  final Widget child;
  final EdgeInsets? padding;
  final bool intrinsic;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => SingleChildScrollView(
      padding: padding ?? EdgeInsets.all(AppLayout.gutter(context)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight:
              (bounds.maxHeight -
                      (padding?.vertical ?? 2 * AppLayout.gutter(context)))
                  .clamp(0, double.infinity),
        ),
        child: intrinsic ? IntrinsicHeight(child: child) : child,
      ),
    ),
  );
}

/// Keep the original mobile section order; rearrange those same sections into
/// two columns only when there is enough space for readable cards.
class ResponsiveSections extends StatelessWidget {
  const ResponsiveSections({
    super.key,
    required this.sections,
    required this.leftSections,
  });
  final List<List<Widget>> sections;
  final List<int> leftSections;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      if (bounds.maxWidth < 900) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: sections.expand((s) => s).toList(),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final i in leftSections) ...sections[i]],
            ),
          ),
          const SizedBox(width: 28),
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < sections.length; i++)
                  if (!leftSections.contains(i)) ...sections[i],
              ],
            ),
          ),
        ],
      );
    },
  );
}

class ResponsiveCards extends StatelessWidget {
  const ResponsiveCards({
    super.key,
    required this.children,
    this.maxColumns = 3,
  });
  final List<Widget> children;
  final int maxColumns;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = (bounds.maxWidth / 320).floor().clamp(1, maxColumns);
      final width = (bounds.maxWidth - 24 * (columns - 1)) / columns;
      return Wrap(
        spacing: 24,
        runSpacing: 24,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Equal-height metric tiles that fill the space instead of retaining a fixed
/// desktop width on phones. Large text reduces the number of columns.
class ResponsiveMetrics extends StatelessWidget {
  const ResponsiveMetrics({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final minimum = MediaQuery.textScalerOf(context).scale(14) > 19
          ? 220.0
          : 150.0;
      final columns = ((bounds.maxWidth + 14) / (minimum + 14)).floor().clamp(
        1,
        4,
      );
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns)
            Padding(
              padding: EdgeInsets.only(
                bottom: start + columns < children.length ? 14 : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var col = 0;
                      col < (children.length - start).clamp(1, columns);
                      col++
                    ) ...[
                      if (col > 0) const SizedBox(width: 14),
                      Expanded(
                        child: start + col < children.length
                            ? children[start + col]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
