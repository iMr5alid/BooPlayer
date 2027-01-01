package org.moonfin.androidtv

import android.app.Activity
import android.app.Application
import android.content.Intent
import java.io.File
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [26, 35], application = Application::class)
class AppUpdateInstallerTest {
    private val activity = Robolectric.buildActivity(Activity::class.java).get()

    private fun put(path: String): File = File(activity.cacheDir, path).apply {
        parentFile!!.mkdirs()
        writeBytes(byteArrayOf(1, 2, 3))
    }

    @Test
    fun `a downloaded update is handed to the installer, which may read it`() {
        val file = put("update/BooPlayer-abc.apk")
        assertTrue(AppUpdateInstaller.install(activity, file.path))
        val intent = shadowOf(activity).nextStartedActivity
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals("application/vnd.android.package-archive", intent.type)
        assertEquals("content", intent.data!!.scheme)
        assertNotEquals(0, intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val read = activity.contentResolver.openInputStream(intent.data!!)!!.use { it.readBytes() }
        assertArrayEquals(byteArrayOf(1, 2, 3), read)
    }

    @Test
    fun `nothing else is handed to it`() {
        for (path in listOf(
            put("other.apk").path,
            put("update/deeper/a.apk").path,
            File(activity.cacheDir, "update/missing.apk").path,
            File(activity.cacheDir, "update/../other.apk").path,
            File(activity.cacheDir, "update").path,
            "",
        )) {
            assertFalse(path, AppUpdateInstaller.install(activity, path))
        }
        assertNull(shadowOf(activity).nextStartedActivity)
    }
}
