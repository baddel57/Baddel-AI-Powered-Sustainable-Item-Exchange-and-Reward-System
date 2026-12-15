import 'package:flutter/material.dart';

import '../services/rewards_service.dart';

class BackendPoints extends StatefulWidget {
  final Widget Function(String points) builder;

  const BackendPoints({super.key, required this.builder});

  @override
  State<BackendPoints> createState() => _BackendPointsState();
}

class _BackendPointsState extends State<BackendPoints> {
  late final Future<int> pointsFuture;

  @override
  void initState() {
    super.initState();
    pointsFuture = RewardsService.getPoints();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: pointsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return widget.builder('Unavailable');
        }

        if (!snapshot.hasData) {
          return widget.builder('...');
        }

        final points = snapshot.data!.toString().replaceAllMapped(
          RegExp(r'\B(?=(\d{3})+(?!\d))'),
          (_) => ',',
        );

        return widget.builder(points);
      },
    );
  }
}
