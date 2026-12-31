import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

/// The name this app goes by.
const appBrandName = 'BooPlayer';

/// Where this app's own source is, which its license asks it to offer.
const appSourceUrl = 'https://github.com/iMr5alid/BooPlayer';

/// The app's logo, for the sign-in pages, the splash and About.
class AppBrand extends StatelessWidget {
  final double height;

  const AppBrand({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    if (!AppScope.current.ownInterface) {
      return Image.asset('assets/images/logo_and_text.png', height: height);
    }
    // The file is white on nothing, so it takes the theme's own color.
    return Image.asset(
      'assets/images/boa_logo.png',
      height: height,
      color: AppColorScheme.accent,
      filterQuality: FilterQuality.medium,
      semanticLabel: appBrandName,
    );
  }
}
