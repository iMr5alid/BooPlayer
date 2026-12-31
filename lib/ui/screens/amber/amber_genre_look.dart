import 'package:flutter/material.dart';

typedef GenreLook = ({IconData icon, Color color});

// Matched by a piece of the name, in the languages a library is likely to be
// scanned in. The narrower genres stand before the wider ones they contain.
const _looks = <(List<String>, GenreLook)>[
  (
    ['science fiction', 'sci-fi', 'sci fi', 'خيال علمي'],
    (icon: Icons.rocket_launch_rounded, color: Color(0xFF7AA7FF)),
  ),
  (
    ['anim', 'أنيميشن', 'انيميشن', 'رسوم', 'أنمي', 'انمي'],
    (icon: Icons.auto_awesome_rounded, color: Color(0xFFFF8AC2)),
  ),
  (
    ['adventure', 'مغامر'],
    (icon: Icons.explore_rounded, color: Color(0xFF5CC8A1)),
  ),
  (
    ['action', 'أكشن', 'اكشن', 'حركة'],
    (icon: Icons.local_fire_department_rounded, color: Color(0xFFFF8A4C)),
  ),
  (
    ['comedy', 'كوميد'],
    (icon: Icons.sentiment_very_satisfied_rounded, color: Color(0xFFFFD166)),
  ),
  (
    ['family', 'kids', 'children', 'عائل', 'أطفال', 'اطفال'],
    (icon: Icons.family_restroom_rounded, color: Color(0xFF8CD867)),
  ),
  (
    ['horror', 'رعب'],
    (icon: Icons.dark_mode_rounded, color: Color(0xFFB07CFF)),
  ),
  (
    ['thriller', 'suspense', 'إثارة', 'اثارة', 'تشويق'],
    (icon: Icons.bolt_rounded, color: Color(0xFFFFB84C)),
  ),
  (
    ['mystery', 'غموض'],
    (icon: Icons.fingerprint_rounded, color: Color(0xFF9AA8FF)),
  ),
  (
    ['crime', 'جريمة'],
    (icon: Icons.gavel_rounded, color: Color(0xFFFF7A7A)),
  ),
  (
    ['romance', 'رومانس'],
    (icon: Icons.favorite_rounded, color: Color(0xFFFF6F91)),
  ),
  (
    ['fantasy', 'فانتازيا', 'فنتازيا', 'خيال'],
    (icon: Icons.auto_fix_high_rounded, color: Color(0xFFC79BFF)),
  ),
  (
    ['drama', 'دراما'],
    (icon: Icons.theater_comedy_rounded, color: Color(0xFFE59BFF)),
  ),
  (
    ['documentary', 'وثائق'],
    (icon: Icons.public_rounded, color: Color(0xFF6FD3E8)),
  ),
  (
    ['history', 'تاريخ'],
    (icon: Icons.account_balance_rounded, color: Color(0xFFD6B98C)),
  ),
  (
    ['war', 'حرب'],
    (icon: Icons.shield_rounded, color: Color(0xFFA7B08A)),
  ),
  (
    ['western', 'غرب'],
    (icon: Icons.landscape_rounded, color: Color(0xFFE0A269)),
  ),
  (
    ['music', 'موسيق'],
    (icon: Icons.music_note_rounded, color: Color(0xFF7FE0C3)),
  ),
  (
    ['sport', 'رياض'],
    (icon: Icons.sports_soccer_rounded, color: Color(0xFF8FD694)),
  ),
  (
    ['reality', 'talk', 'واقع', 'حواري'],
    (icon: Icons.mic_rounded, color: Color(0xFFFFA8A8)),
  ),
];

/// The icon and the color [genre]'s chip wears, or null for a genre without a
/// picture of its own.
GenreLook? genreLook(String genre) {
  final name = genre.toLowerCase();
  for (final (needles, look) in _looks) {
    if (needles.any(name.contains)) return look;
  }
  return null;
}
