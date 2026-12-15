import 'package:flutter/material.dart';

import '../services/api_service.dart';

class BackendUserName extends StatefulWidget {
  final String prefix;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  const BackendUserName({
    super.key,
    this.prefix = '',
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  @override
  State<BackendUserName> createState() => _BackendUserNameState();
}

class _BackendUserNameState extends State<BackendUserName> {
  late final Future<String> _nameFuture;

  @override
  void initState() {
    super.initState();
    _nameFuture = loadName();
  }

  Future<String> loadName() async {
    final response = await ApiService.get('/users/me');

    if (response is! Map ||
        response['role'] != 'user' ||
        response['is_active'] != true) {
      throw const ApiException('Invalid user account.');
    }

    final name = (response['full_name'] ?? '').toString().trim();

    return name.isEmpty ? 'User' : name;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _nameFuture,
      builder: (context, snapshot) {
        final String name;

        if (snapshot.hasError) {
          name = 'User';
        } else if (!snapshot.hasData) {
          name = '...';
        } else {
          name = snapshot.data!;
        }

        return Text(
          '${widget.prefix}$name',
          style: widget.style,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          textAlign: widget.textAlign,
        );
      },
    );
  }
}