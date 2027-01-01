import 'package:flutter/material.dart';

/// The cartoon pictures a viewer can go by. Their ids are kept on people's
/// devices, so an id stays with its picture.
abstract final class AmberAvatars {
  static const men = [
    'm1', 'm2', 'm3', 'm4', 'm5', 'm6', //
    'm7', 'm8', 'm9', 'm10', 'm11', 'm12',
  ];

  static const women = [
    'f1', 'f2', 'f3', 'f4', 'f5', 'f6', //
    'f7', 'f8', 'f9', 'f10', 'f11', 'f12',
  ];

  static bool has(String? id) => men.contains(id) || women.contains(id);

  static ImageProvider image(String id) =>
      AssetImage('assets/avatars/$id.webp');
}

/// One of [AmberAvatars], filling the square it's given.
class AmberAvatarFace extends StatelessWidget {
  final String id;

  const AmberAvatarFace({super.key, required this.id});

  @override
  Widget build(BuildContext context) => Image(
    image: AmberAvatars.image(id),
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
    gaplessPlayback: true,
  );
}
