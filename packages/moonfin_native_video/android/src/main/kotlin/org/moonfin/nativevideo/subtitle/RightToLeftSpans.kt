package org.moonfin.nativevideo.subtitle

import android.text.BidiFormatter
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextDirectionHeuristics
import androidx.media3.common.text.Cue

/** Zero width, neutral to direction, and never part of a line's own words here. */
private const val FILLER = '\u200C'

private const val SPAN_KIND_MASK = Spanned.SPAN_POINT_MARK_MASK

/** A line of the source, where it lands in the rebuilt text, and how far its spans move. */
private class WrappedLine(val start: Int, val end: Int, val landing: Int, val shift: Int)

/**
 * This cue with its styles placed so they still cover the right letters after
 * Media3 has wrapped its right to left text.
 *
 * Media3 puts invisible direction marks around every line of such a cue and then
 * moves the styles, counting one mark before the line and one after. On a device
 * set to Arabic there are two of each, so a style ended one letter early on the
 * first line and three early on the second. Those letters lost the Arabic font
 * and broke off their word. Fixed in Media3 after 1.10.1, by which time this can go.
 *
 * Each line gets as many zero width characters as Media3 miscounts, which leaves
 * room to move the styles by the same amount, so its count comes out right.
 */
internal fun Cue.withSpansSettled(): Cue {
    val words = text as? Spanned ?: return this
    if (!media3Wraps(words)) return this
    val spans = words.getSpans(0, words.length, Any::class.java)
    if (spans.isEmpty()) return this
    // Media3 counts two characters for this line ending and writes back one.
    val source = SpannableStringBuilder(words)
    for (at in source.length - 2 downTo 0) {
        if (source[at] == '\r' && source[at + 1] == '\n') source.delete(at, at + 1)
    }

    val formatter = BidiFormatter.getInstance()
    val built = SpannableStringBuilder()
    val lines = mutableListOf<WrappedLine>()
    var marks = 0
    var counted = 0
    var start = 0
    for (line in source.split('\n')) {
        val wrapped = formatter.unicodeWrap(line, TextDirectionHeuristics.LTR)
        val added = wrapped.length - line.length
        // One mark goes on the side that needs it, more go evenly on both.
        val before = if (added == 1) (if (wrapped.startsWith(line)) 0 else 1) else added / 2
        if (added > 0) counted++
        val shift = marks + before - counted
        if (added > 0) counted++
        marks += added

        if (lines.isNotEmpty()) built.append('\n')
        repeat(-shift) { built.append(FILLER) }
        lines += WrappedLine(start, start + line.length, built.length, shift)
        built.append(line)
        repeat(shift) { built.append(FILLER) }
        start += line.length + 1
    }

    for (span in spans) {
        val from = source.getSpanStart(span)
        val to = source.getSpanEnd(span)
        val first = lines.firstOrNull { it.start < it.end && from < it.end } ?: continue
        val last = lines.lastOrNull { it.start < it.end && to > it.start } ?: continue
        val newStart = first.landing + maxOf(from - first.start, 0) + first.shift
        val newEnd = last.landing + minOf(to, last.end) - last.start + last.shift
        if (newStart >= newEnd) continue
        val flags = source.getSpanFlags(span)
        // A paragraph style has to touch a line break, which the marks get between.
        val kept = if (flags and SPAN_KIND_MASK != Spanned.SPAN_PARAGRAPH) flags
        else flags and SPAN_KIND_MASK.inv() or Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
        built.setSpan(span, newStart, newEnd, kept)
    }
    return buildUpon().setText(built).build()
}

/** The same test Media3 uses to decide whether it wraps a cue. */
private fun media3Wraps(text: CharSequence): Boolean {
    var at = 0
    while (at < text.length) {
        val code = Character.codePointAt(text, at)
        when (Character.getDirectionality(code)) {
            Character.DIRECTIONALITY_RIGHT_TO_LEFT,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_EMBEDDING,
            Character.DIRECTIONALITY_RIGHT_TO_LEFT_OVERRIDE,
            -> return true
        }
        at += Character.charCount(code)
    }
    return false
}
