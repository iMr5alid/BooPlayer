package org.moonfin.nativevideo.subtitle

import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.UnderlineSpan
import androidx.media3.common.text.Cue
import java.util.Locale
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28, 34], manifest = Config.NONE)
class RightToLeftSpansTest {
    private val before = Locale.getDefault()

    @After
    fun restoreLocale() = Locale.setDefault(before)

    /** What the painter does to a cue's text before it draws it. */
    private fun wrappedByMedia3(text: CharSequence): Spanned {
        val wrap = Class.forName("androidx.media3.ui.BidiUtils")
            .getDeclaredMethod("wrapText", CharSequence::class.java)
        wrap.isAccessible = true
        return wrap.invoke(null, text) as Spanned
    }

    private fun Spanned.covered(type: Class<*>): List<String> =
        getSpans(0, length, type).sortedBy { getSpanStart(it) }
            .map { span -> substring(getSpanStart(span), getSpanEnd(span)).filterNot(::isMark) }

    private fun isMark(char: Char) = char in "\u200C\u200E\u200F\u202A\u202B\u202C"

    private fun faced(text: CharSequence) =
        Cue.Builder().setText(text).build().withArabicFace(Typeface.SERIF)

    private fun inBothLanguages(check: (String) -> Unit) {
        for (language in listOf("ar", "en")) {
            Locale.setDefault(Locale.forLanguageTag(language))
            check(language)
        }
    }

    @Test
    fun media3StillDropsTheLastLetterByItself() {
        Locale.setDefault(Locale.forLanguageTag("ar"))
        val drawn = wrappedByMedia3(faced("لا، لا أبكي...").text!!)
        assertNotEquals(listOf("لا، لا أبكي"), drawn.covered(ArabicFaceSpan::class.java))
    }

    @Test
    fun everyLetterKeepsTheArabicFace() = inBothLanguages { language ->
        for (text in LINES) {
            val cue = faced(text)
            val wanted = (cue.text as Spanned).covered(ArabicFaceSpan::class.java)
                .map { it.replace("\r\n", "\n") }
            val drawn = wrappedByMedia3(cue.withSpansSettled().text!!)
            assertEquals("$language: $text", wanted, drawn.covered(ArabicFaceSpan::class.java))
            assertEquals(
                "$language: $text",
                text.replace("\r\n", "\n").filterNot(::isMark),
                drawn.toString().filterNot(::isMark),
            )
        }
    }

    @Test
    fun theOutlineCoversTheWholeCue() = inBothLanguages { language ->
        for (text in LINES) {
            val outline = SubtitleEdgeSpan(2f, true, 0, 0f, 0f)
            val drawn = wrappedByMedia3(faced(text).withEdges(outline).withSpansSettled().text!!)
            val whole = text.replace("\r\n", "\n").trim('\n').filterNot(::isMark)
            assertEquals("$language: $text", listOf(whole), drawn.covered(SubtitleEdgeSpan::class.java))
        }
    }

    @Test
    fun everyPossibleStyleStaysOnItsLetters() = inBothLanguages { language ->
        val text = "قال Sam:\n\nلا، 15 مرّة\nOK يا فتى."
        for (from in text.indices) for (to in from + 1..text.length) {
            val styled = SpannableString(text)
            styled.setSpan(UnderlineSpan(), from, to, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            val wanted = text.substring(from, to).trim('\n')
            val drawn = wrappedByMedia3(Cue.Builder().setText(styled).build().withSpansSettled().text!!)
            assertEquals(
                "$language $from..$to",
                listOf(wanted).filter { it.isNotEmpty() },
                drawn.covered(UnderlineSpan::class.java),
            )
        }
    }

    @Test
    fun aParagraphStyleDoesNotBreakTheDraw() = inBothLanguages {
        val styled = SpannableString("لا، لا أبكي\nيا فتى")
        styled.setSpan(UnderlineSpan(), 0, 12, Spanned.SPAN_PARAGRAPH)
        val drawn = wrappedByMedia3(Cue.Builder().setText(styled).build().withSpansSettled().text!!)
        assertEquals(listOf("لا، لا أبكي"), drawn.covered(UnderlineSpan::class.java))
    }

    @Test
    fun textMedia3DoesNotWrapIsLeftAlone() {
        val latin = SpannableString("Hello ٣")
        latin.setSpan(UnderlineSpan(), 0, 5, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val cue = Cue.Builder().setText(latin).build()
        assertSame(cue, cue.withSpansSettled())
        val plain = Cue.Builder().setText("مرحبا").build()
        assertSame(plain, plain.withSpansSettled())
    }

    private companion object {
        // The first five are the lines a viewer sent pictures of.
        val LINES = listOf(
            "تبدو كما توقّعت تمامًا.",
            "- لا يا (فرانك)، لا عليكَ.\n- لا، إنّها أمور جمّة",
            "لا، لا أبكي...",
            "ولكنّ ذلك...",
            "رأيتُ معنى الشجاعة في أيّامي يا فتى.",
            "\u202Bلا، لا أبكي...\u202C",
            "\u200Fولكنّ ذلك...",
            "مرحبا\r\nكيف حالك؟",
            "Frank: لا عليكَ",
            "لا عليكَ يا Frank",
            "واحد\nاثنان\nثلاثة\nأربعة",
            "مرحبا\n\nكيف حالك؟",
            "هذا iPhone 15 جديد\nOK، تمام",
            "ا",
        )
    }
}
