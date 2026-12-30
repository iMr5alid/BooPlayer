package org.moonfin.nativevideo.subtitle

import android.graphics.Typeface
import android.text.Spanned
import android.text.SpannableString
import android.text.TextPaint
import android.text.style.UnderlineSpan
import androidx.media3.common.text.Cue
import androidx.media3.common.text.LanguageFeatureSpan
import java.io.File
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ArabicSubtitleFaceTest {
    private fun runs(text: String) = arabicRuns(text).map { text.substring(it) }

    @Test
    fun aSentenceIsOneRunWithItsSpacesAndPunctuation() {
        assertEquals(listOf("لا، لن أذهب معك"), runs("- لا، لن أذهب معك!"))
        assertEquals(listOf("مرحبا\nكيف حالك؟"), runs("مرحبا\nكيف حالك؟"))
    }

    @Test
    fun latinWordsAndDigitsStayOutside() {
        assertEquals(listOf("هذا", "جديد"), runs("هذا iPhone 15 جديد"))
        assertEquals(emptyList<String>(), runs("Hello there"))
        assertEquals(emptyList<String>(), runs("\u061CHello"))
    }

    @Test
    fun aCueWithoutArabicIsLeftAlone() {
        val cue = Cue.Builder().setText("Hello").build()
        assertSame(cue, cue.withArabicFace(Typeface.SERIF))
        val arabic = Cue.Builder().setText("مرحبا").build()
        assertSame(arabic, arabic.withArabicFace(null))
    }

    @Test
    fun theFaceCoversTheArabicOnlyAndOtherStylesStay() {
        val text = SpannableString("Khaled: أهلا")
        text.setSpan(UnderlineSpan(), 0, 6, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val styled = Cue.Builder().setText(text).build().withArabicFace(Typeface.SERIF).text as Spanned
        val face = styled.getSpans(0, styled.length, ArabicFaceSpan::class.java).single()
        assertEquals(8, styled.getSpanStart(face))
        assertEquals(12, styled.getSpanEnd(face))
        assertTrue(face is LanguageFeatureSpan)
        assertEquals(1, styled.getSpans(0, styled.length, UnderlineSpan::class.java).size)

        val paint = TextPaint().apply { typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD) }
        face.updateMeasureState(paint)
        assertSame(Typeface.SERIF, paint.typeface)
        assertTrue(paint.isFakeBoldText)
    }

    @Test
    fun theBundledFontHasTheLettersArabicSubtitlesUse() {
        val file = File("src/main/assets/${ArabicSubtitleFace.ASSET}")
        val missing = LETTERS.filterNot { covers(ByteBuffer.wrap(file.readBytes()), it.code) }
        assertEquals("", missing)
    }

    /** Whether the font's Unicode table (cmap format 4) gives [code] a glyph. */
    private fun covers(font: ByteBuffer, code: Int): Boolean {
        fun short(at: Int) = font.getShort(at).toInt() and 0xFFFF
        val cmap = (0 until short(4)).map { 12 + it * 16 }
            .first { font.getInt(it) == 0x636D6170 }.let { font.getInt(it + 8) }
        val table = (0 until short(cmap + 2)).map { cmap + font.getInt(cmap + 4 + it * 8 + 4) }
            .first { short(it) == 4 }
        val doubled = short(table + 6)
        val ends = table + 14
        val starts = ends + doubled + 2
        val segment = (0 until doubled step 2).first { short(ends + it) >= code }
        if (short(starts + segment) > code) return false
        val delta = short(starts + doubled + segment)
        val offsetAt = starts + 2 * doubled + segment
        val offset = short(offsetAt)
        if (offset == 0) return (code + delta) and 0xFFFF != 0
        return short(offsetAt + offset + (code - short(starts + segment)) * 2) != 0
    }

    private companion object {
        const val LETTERS =
            "ابتثجحخدذرزسشصضطظعغفقكلمنهويءآأؤإئىة،؛؟ًٌٍَُِّْ٠١٢٣٤٥٦٧٨٩پچژگ"
    }
}
