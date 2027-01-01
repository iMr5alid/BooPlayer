import 'package:flutter/material.dart';

import '../../../data/models/aggregated_item.dart';
import '../bidi_text.dart';

/// What [item] is about, seen once it's in the language of the app or is known
/// not to be had in it. Its room is there from the start, so nothing around it
/// moves when it comes. Takes none for a title nobody wrote of.
class AmberAbout extends StatelessWidget {
  final AggregatedItem item;
  final int maxLines;
  final TextStyle? style;

  /// Said in place of nothing.
  final String? without;

  const AmberAbout({
    super.key,
    required this.item,
    required this.maxLines,
    this.style,
    this.without,
  });

  /// Whether the words of [item] are still on their way.
  static bool isWaiting(AggregatedItem item) =>
      (item.overview ?? '').trim().isEmpty &&
      (item.serverOverview ?? '').trim().isNotEmpty;

  /// Whether there's anything to say, now or in a moment.
  static bool has(AggregatedItem item) =>
      isWaiting(item) || (item.overview ?? '').trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final waiting = isWaiting(item);
    final said = (waiting ? item.serverOverview : item.overview)?.trim() ?? '';
    final words = said.isEmpty ? without ?? '' : said;
    if (words.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      excluding: waiting,
      child: AnimatedOpacity(
        opacity: waiting ? 0 : 1,
        duration: const Duration(milliseconds: 250),
        child: BidiText(
          words,
          paragraph: true,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
    );
  }
}
