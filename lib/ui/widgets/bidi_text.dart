import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

/// The direction [text] reads in, going by its first letter and not by the
/// interface's language.
TextDirection textDirectionOf(String text) =>
    Bidi.startsWithRtl(text) ? TextDirection.rtl : TextDirection.ltr;

/// [align] as a side of the screen in a [layout] direction, so text drawn in
/// its own direction still sits where the layout puts it.
TextAlign screenTextAlign(TextAlign? align, TextDirection layout) {
  final rtl = layout == TextDirection.rtl;
  return switch (align ?? TextAlign.start) {
    TextAlign.start => rtl ? TextAlign.right : TextAlign.left,
    TextAlign.end => rtl ? TextAlign.left : TextAlign.right,
    final other => other,
  };
}

/// Text that may not be in the interface's language, such as a title or an
/// overview from the server. It's laid out in the direction it reads in, so
/// its punctuation and its ellipsis land at its end, and it keeps the side of
/// the screen the layout gives it.
class BidiText extends StatelessWidget {
  final String? data;
  final InlineSpan? span;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  /// Whether it starts at the side its own language does instead. Lines of a
  /// paragraph look ragged at the side they start from otherwise.
  final bool paragraph;

  const BidiText(
    String this.data, {
    super.key,
    this.paragraph = false,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  }) : span = null;

  const BidiText.rich(
    InlineSpan this.span, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  }) : data = null,
       paragraph = false;

  @override
  Widget build(BuildContext context) {
    final span = this.span ?? TextSpan(text: data);
    if (paragraph) {
      // As wide as it may be, or a short one would hang at the page's side.
      return SizedBox(
        width: double.infinity,
        child: Text.rich(
          span,
          style: style,
          textDirection: textDirectionOf(span.toPlainText()),
          textAlign: TextAlign.start,
          maxLines: maxLines,
          overflow: overflow,
        ),
      );
    }
    return Text.rich(
      span,
      style: style,
      textDirection: textDirectionOf(span.toPlainText()),
      textAlign: screenTextAlign(
        textAlign ?? DefaultTextStyle.of(context).textAlign,
        Directionality.of(context),
      ),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
