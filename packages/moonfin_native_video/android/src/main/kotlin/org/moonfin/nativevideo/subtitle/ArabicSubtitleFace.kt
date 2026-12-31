package org.moonfin.nativevideo.subtitle

import android.content.Context
import android.graphics.Typeface
import android.graphics.fonts.Font
import android.graphics.fonts.FontFamily
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.TextPaint
import android.text.style.MetricAffectingSpan
import android.util.Log
import androidx.media3.common.text.Cue
import androidx.media3.common.text.LanguageFeatureSpan

/**
 * One Arabic face for text subtitles (SRT, WebVTT) on every device.
 *
 * None of the caption fonts carry Arabic, so its letters came from whatever
 * Arabic font the phone's maker ships, which differs in shape and weight from
 * one device to the next. The bundled Noto Sans Arabic draws them instead. Only
 * the Arabic runs of a line take it, so Latin words beside them keep the font
 * the viewer picked.
 *
 * The font and the idea come from Silo's ArabicSubtitleTypeface.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later). The font is
 * subset to Arabic with its line metrics set to Roboto's, so a line keeps its
 * height. It is under the SIL Open Font License, see
 * assets/fonts/noto_arabic_license.txt.
 */
internal object ArabicSubtitleFace {
    const val ASSET = "fonts/noto_sans_arabic_subtitle.ttf"
    private const val TAG = "MoonfinSubtitles"

    private var face: Typeface? = null
    private var tried = false

    /** The face, or null when it can't load and the phone's own Arabic font has to do. */
    @Synchronized
    fun get(context: Context): Typeface? {
        if (!tried) {
            tried = true
            face = try {
                load(context)
            } catch (e: Exception) {
                Log.w(TAG, "The Arabic subtitle font failed to load", e)
                null
            }
        }
        return face
    }

    private fun load(context: Context): Typeface {
        val assets = context.applicationContext.assets
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return Typeface.createFromAsset(assets, ASSET)
        val family = FontFamily.Builder(Font.Builder(assets, ASSET).build()).build()
        // The spaces and full stops inside an Arabic run aren't in the subset.
        return Typeface.CustomFallbackBuilder(family).setSystemFallback("sans-serif").build()
    }
}

/**
 * Draws its text in [face]. A language feature span, so it stays when embedded
 * styles are off, and a metric one, so the line is measured in that face too.
 */
internal class ArabicFaceSpan(private val face: Typeface) : MetricAffectingSpan(), LanguageFeatureSpan {
    override fun updateDrawState(paint: TextPaint) = apply(paint)

    override fun updateMeasureState(paint: TextPaint) = apply(paint)

    private fun apply(paint: TextPaint) {
        // Only the regular weight is bundled.
        if (paint.typeface?.isBold == true) paint.isFakeBoldText = true
        paint.typeface = face
    }
}

/**
 * Letters the bundled face draws. The invisible Arabic Letter Mark (U+061C)
 * doesn't count, so on its own it can't switch the font of a Latin line.
 */
private fun isArabic(char: Char): Boolean = char != '\u061C' && (
    char in '\u0600'..'\u06FF' || char in '\u0750'..'\u077F' || char in '\u0870'..'\u08FF' ||
        char in '\uFB50'..'\uFDFF' || char in '\uFE70'..'\uFEFC'
    )

/**
 * The Arabic stretches of [text]. What stands between two Arabic words without
 * being a letter or digit, such as a space, belongs to the stretch, so a
 * sentence is shaped in one go.
 */
internal fun arabicRuns(text: CharSequence): List<IntRange> {
    val runs = mutableListOf<IntRange>()
    var start = -1
    var last = -1
    for (index in text.indices) {
        val char = text[index]
        if (isArabic(char)) {
            if (start < 0) start = index
            last = index
        } else if (start >= 0 && (char.isLetterOrDigit() || char.isSurrogate())) {
            runs += start..last
            start = -1
        }
    }
    if (start >= 0) runs += start..last
    return runs
}

/** This cue with its Arabic in [face], or as it is without any. */
internal fun Cue.withArabicFace(face: Typeface?): Cue {
    val words = text ?: return this
    if (face == null) return this
    val runs = arabicRuns(words)
    if (runs.isEmpty()) return this
    val styled = SpannableString(words)
    for (run in runs) {
        styled.setSpan(ArabicFaceSpan(face), run.first, run.last + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }
    return buildUpon().setText(styled).build()
}
