package org.moonfin.androidtv

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import java.io.File

/**
 * Opens Android's installer on an update the app downloaded. Android asks the
 * viewer first, and refuses a file signed with another key than the app's.
 */
object AppUpdateInstaller {
    const val CHANNEL = "org.moonfin.androidtv/app_update"
    private const val FOLDER = "update"

    fun install(activity: Activity, path: String): Boolean {
        val file = File(path).canonicalFile
        // Only what the app put in its own folder for updates.
        if (file.parentFile != File(activity.cacheDir, FOLDER).canonicalFile || !file.isFile) {
            return false
        }
        val uri = DownloadFileProvider.uriFor(activity, file.path) ?: return false
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            activity.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
