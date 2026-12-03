package com.closet.closet_rail

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * "Add to Ambara" in Android's share menu: a link (text) or a picture from another app. It keeps the item in the app's
 * cache folder, brings the one running copy of Ambara to the front (MainActivity) and is gone; lib/files.dart sharedIn
 * takes it from there. Not MainActivity itself, which Android would start a second time inside the other app's task.
 * Off in the manifest; lib/files.dart shareMenu switches it on while Shopping is on.
 */
class ShareInActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val item = intent
        if (savedInstanceState != null || item?.action != Intent.ACTION_SEND) return done()
        // the picture may be read only while this activity is open, so it closes after the copy
        thread {
            try {
                keep(item)
            } catch (e: Throwable) { // gone, not ours to read, or too large: Ambara opens without it
                android.util.Log.w("ClosetShare", "not kept", e)
            }
            runOnUiThread { done() }
        }
    }

    private fun done() {
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        )
        finish()
    }

    private fun keep(item: Intent) {
        val text = item.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.take(4000)
        @Suppress("DEPRECATION")
        val uri = if (item.type?.startsWith("image/") == true) item.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) else null
        // only another app's picture: never a path, or one of Ambara's own files
        val theirs = uri?.takeIf { it.scheme == "content" && it.authority?.startsWith(packageName) != true }
        val picture = theirs?.let { picture(it, 900f, 1400f) }
        // sharp enough to read, if it is an order's screenshot (lib/shot_flow.dart); without it the photo still comes
        val page = theirs?.let { runCatching { picture(it, 1440f, 3200f) }.getOrNull() }
        take(this) // an older one nobody took
        val dir = folder(this).apply { mkdirs() }
        if (text != null) File(dir, "text").writeText(text)
        if (picture != null) File(dir, "picture").writeBytes(picture)
        if (page != null) File(dir, "page").writeBytes(page)
    }

    /** As the photo picker gives them (lib/closet_store.dart pickPhoto), 900 x 1400 at most: [w] x [h], the right way up. */
    private fun picture(uri: Uri, w: Float, h: Float): ByteArray? {
        if (Build.VERSION.SDK_INT < 28) return contentResolver.openInputStream(uri)?.use { it.readBytes() }
        val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver, uri)) { decoder, info, _ ->
            val k = min(1f, min(w / info.size.width, h / info.size.height))
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            decoder.setTargetSize(max(1, (info.size.width * k).roundToInt()), max(1, (info.size.height * k).roundToInt()))
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(if (bitmap.hasAlpha()) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG, 85, out)
        return out.toByteArray()
    }

    companion object {
        private fun folder(context: Context) = File(context.cacheDir, "shared")

        /** What was kept, once: {"text", "picture", "page"}, or null when there is nothing. */
        fun take(context: Context): Map<String, Any?>? {
            val text = File(folder(context), "text")
            val picture = File(folder(context), "picture")
            val page = File(folder(context), "page")
            if (!text.exists() && !picture.exists()) return null
            val out = mapOf(
                "text" to if (text.exists()) text.readText() else null,
                "picture" to if (picture.exists()) picture.readBytes() else null,
                "page" to if (page.exists()) page.readBytes() else null,
            )
            text.delete()
            picture.delete()
            page.delete()
            return out
        }

        fun enable(context: Context, on: Boolean) = context.packageManager.setComponentEnabledSetting(
            ComponentName(context, ShareInActivity::class.java),
            if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }
}
