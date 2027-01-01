import 'package:flutter/material.dart';

/// A title's logo, or its name where there's no logo or its picture can't be
/// had: a title never goes without either.
class AmberLogoOr extends StatefulWidget {
  final String? logo;

  /// Draws the logo, and calls back when its picture fails.
  final Widget Function(String logo, VoidCallback failed) mark;
  final Widget name;

  const AmberLogoOr({
    super.key,
    required this.logo,
    required this.mark,
    required this.name,
  });

  @override
  State<AmberLogoOr> createState() => _AmberLogoOrState();
}

class _AmberLogoOrState extends State<AmberLogoOr> {
  String? _failed;

  void _fail(String logo) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _failed != logo) setState(() => _failed = logo);
  });

  @override
  Widget build(BuildContext context) {
    final logo = widget.logo;
    return logo == null || logo == _failed
        ? widget.name
        : widget.mark(logo, () => _fail(logo));
  }
}
