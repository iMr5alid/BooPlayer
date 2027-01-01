import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// What a viewer can ask to feel, and the genres that go with it.
enum Feeling {
  thrills(Icons.bolt_rounded, [
    'thriller', 'suspense', 'إثارة', 'اثارة', 'تشويق', //
  ]),
  laughs(Icons.sentiment_very_satisfied_rounded, ['comedy', 'كوميد']),
  rush(Icons.local_fire_department_rounded, [
    'action', 'أكشن', 'اكشن', 'حركة', //
  ]),
  mystery(Icons.fingerprint_rounded, [
    'mystery', 'crime', 'غموض', 'جريمة', //
  ]),
  scares(Icons.dark_mode_rounded, ['horror', 'رعب']),
  romance(Icons.favorite_rounded, ['romance', 'رومانس']),
  moved(Icons.water_drop_rounded, ['drama', 'دراما']),
  otherWorld(Icons.rocket_launch_rounded, [
    'science fiction', 'sci-fi', 'sci fi', 'fantasy', //
    'خيال علمي', 'فانتازيا', 'فنتازيا', 'خيال',
  ]),
  adventure(Icons.explore_rounded, ['adventure', 'مغامر']),
  family(Icons.weekend_rounded, [
    'family', 'kids', 'children', 'animation', //
    'عائل', 'أطفال', 'اطفال', 'أنيميشن', 'انيميشن', 'رسوم',
  ]),
  curious(Icons.public_rounded, [
    'documentary', 'history', 'وثائق', 'تاريخ', //
  ]);

  const Feeling(this.icon, this._pieces);

  final IconData icon;

  /// Pieces of the genres' names, in the languages a library is likely to be
  /// scanned in.
  final List<String> _pieces;

  String label(AppLocalizations l10n) => switch (this) {
    thrills => l10n.feelThrills,
    laughs => l10n.feelLaughs,
    rush => l10n.feelRush,
    mystery => l10n.feelMystery,
    scares => l10n.feelScares,
    romance => l10n.feelRomance,
    moved => l10n.feelMoved,
    otherWorld => l10n.feelOtherWorld,
    adventure => l10n.feelAdventure,
    family => l10n.feelFamily,
    curious => l10n.feelCurious,
  };

  /// The ones of [genres], a server's own names, that go with it.
  List<String> among(Iterable<String> genres) => [
    for (final genre in genres)
      if (_pieces.any(genre.toLowerCase().contains)) genre,
  ];
}
