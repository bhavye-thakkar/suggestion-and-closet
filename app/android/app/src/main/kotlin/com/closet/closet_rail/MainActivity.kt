package com.closet.closet_rail

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.android.gms.tasks.Tasks
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.ByteBufferExtractor
import com.google.mediapipe.tasks.components.containers.NormalizedKeypoint
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.imagesegmenter.ImageSegmenter
import com.google.mediapipe.tasks.vision.interactivesegmenter.InteractiveSegmenter
import com.google.mediapipe.tasks.vision.interactivesegmenter.InteractiveSegmenterOptions
import com.google.mediapipe.tasks.vision.interactivesegmenter.Stroke
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.concurrent.thread

/** Answers lib/files.dart (the system's "save as" and "open" windows for the export file),
 * lib/cutout_io.dart (the cut-out's models, [Vision]) and lib/account_flow.dart (a store's own browser, [Stores]). */
class MainActivity : FlutterActivity() {
    private var reply: MethodChannel.Result? = null
    private var bytes: ByteArray? = null
    private val vision by lazy { Vision(this) }
    private val stores by lazy { Stores(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Stores.forget(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "closet/stores").setMethodCallHandler { call, result -> stores.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "closet/vision").setMethodCallHandler { call, result -> vision.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "closet/files").setMethodCallHandler { call, result ->
            if (call.method == "paste") return@setMethodCallHandler pasted(result)
            if (call.method == "view") return@setMethodCallHandler openLink(call.argument<String>("url"), result)
            if (call.method == "shared") return@setMethodCallHandler shared(result)
            // ChatGPT's sign-in (Secret.kt)
            if (call.method == "secret") return@setMethodCallHandler result.success(Secret.read(this))
            if (call.method == "signIn") return@setMethodCallHandler result.success(Secret.signIn(this, call.argument<String>("url")))
            if (call.method == "front") return@setMethodCallHandler result.success(Secret.toFront(this).let { null })
            if (call.method == "keepSecret") return@setMethodCallHandler try {
                result.success(Secret.write(this, call.argument<String>("text")!!).let { null })
            } catch (e: Exception) {
                result.error("secret", "This phone couldn’t keep the sign-in.", null)
            }
            if (call.method == "shareIn") {
                ShareInActivity.enable(this, call.argument<Boolean>("on") == true)
                return@setMethodCallHandler result.success(null)
            }
            // measuring builds only (lib/perf.dart): `am start ... --es perf glass,shadow` turns those effects off
            if (call.method == "perf") return@setMethodCallHandler result.success(intent.getStringExtra("perf"))
            val intent = when (call.method) {
                "save" -> Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/json").putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*") // some file apps don't know .json
                else -> return@setMethodCallHandler result.notImplemented()
            }.addCategory(Intent.CATEGORY_OPENABLE)
            reply?.success(null) // a window left open before: that one is over
            reply = result
            bytes = call.argument<ByteArray>("bytes")
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(intent, if (call.method == "save") SAVE else OPEN)
            } catch (e: ActivityNotFoundException) {
                reply = null
                result.error("none", "This phone has no file app.", null)
            }
        }
    }

    /** The picture on the clipboard (a piece copied out of a photo) as bytes, or null when there is none. */
    private fun pasted(result: MethodChannel.Result) {
        val clip = (getSystemService(CLIPBOARD_SERVICE) as android.content.ClipboardManager).primaryClip
        val uri = clip?.let { c -> (0 until c.itemCount).firstNotNullOfOrNull { c.getItemAt(it).uri } }
        if (uri == null || contentResolver.getType(uri)?.startsWith("image/") != true) return result.success(null)
        thread {
            val bytes = try {
                contentResolver.openInputStream(uri)?.use { it.readBytes() }
            } catch (e: Exception) { // gone, or not ours to read
                null
            }
            runOnUiThread { result.success(bytes) }
        }
    }

    /** What another app shared to "Add to Ambara" (ShareInActivity), once; null when there is nothing. */
    private fun shared(result: MethodChannel.Result) {
        thread {
            val item = try {
                ShareInActivity.take(this)
            } catch (e: Exception) {
                null
            }
            runOnUiThread { result.success(item) }
        }
    }

    /** A store's page in the phone's browser (lib/files.dart openLink): https only, never read by the app. */
    private fun openLink(url: String?, result: MethodChannel.Result) {
        if (url?.startsWith("https://") != true) return result.success(false)
        try {
            startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.success(false)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (stores.onResult(requestCode, data)) return
        if (requestCode != SAVE && requestCode != OPEN) {
            @Suppress("DEPRECATION")
            return super.onActivityResult(requestCode, resultCode, data)
        }
        val result = reply ?: return
        val out = bytes
        reply = null
        bytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        thread {
            try {
                val done: Any = if (requestCode == SAVE) {
                    contentResolver.openOutputStream(uri, "wt")!!.use { it.write(out!!) }
                    true
                } else {
                    // by way of a file (lib/files.dart reads it, then deletes it): as bytes it would be three times in Java's small memory
                    val copy = java.io.File(cacheDir, "import.json")
                    contentResolver.openInputStream(uri)!!.use { from -> copy.outputStream().use { from.copyTo(it) } }
                    copy.path
                }
                runOnUiThread { result.success(done) }
            } catch (e: Throwable) { // a huge file can also run out of memory
                runOnUiThread { result.error("io", e.message ?: "Could not use that file.", null) }
            }
        }
    }

    private companion object {
        const val SAVE = 4101
        const val OPEN = 4102
    }
}

/**
 * The cut-out's models, one at a time on a worker thread; nothing leaves the phone. "classes": MediaPipe's
 * multiclass selfie segmenter, a class a pixel. "subject": MagicTouch (MediaPipe, as the website) on the
 * object at the photo's middle, or at "x" and "y" (fractions of the photo: a touch and hold). "subjectKit":
 * ML Kit's subject there, Android's own; its model comes through Google Play services, asked for on the first
 * try, so it answers nothing until that is on the phone. "text": ML Kit's reader (order screenshots), see [text].
 * Masks are a byte a pixel (1 = the object) at the photo's size; the photo comes as RGBA bytes.
 */
private class Vision(private val activity: Activity) {
    private val worker = Executors.newSingleThreadExecutor()
    private var clothes: ImageSegmenter? = null
    private var objects: InteractiveSegmenter? = null
    private var kitAsked = false
    private val kit by lazy {
        SubjectSegmentation.getClient(
            SubjectSegmenterOptions.Builder()
                .enableMultipleSubjects(SubjectSegmenterOptions.SubjectResultOptions.Builder().enableConfidenceMask().build())
                .build()
        )
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        val rgba = call.argument<ByteArray>("rgba")
        val w = call.argument<Int>("w")
        val h = call.argument<Int>("h")
        if (rgba == null || w == null || h == null || rgba.size != w * h * 4) return result.error("args", "rgba, w and h", null)
        val atX = (call.argument<Double>("x") ?: 0.5).toFloat()
        val atY = (call.argument<Double>("y") ?: 0.5).toFloat()
        worker.execute {
            try {
                val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).apply { copyPixelsFromBuffer(ByteBuffer.wrap(rgba)) }
                val out = when (call.method) {
                    "classes" -> classes(bitmap, w, h)
                    "subject" -> subject(bitmap, w, h, atX, atY)
                    "subjectKit" -> subjectKit(bitmap, w, h, atX, atY)
                    "text" -> text(bitmap)
                    else -> return@execute activity.runOnUiThread { result.notImplemented() }
                }
                activity.runOnUiThread { result.success(out) }
            } catch (e: Throwable) {
                android.util.Log.w("ClosetVision", "${call.method} failed", e) // Dart falls back to colours quietly
                activity.runOnUiThread { result.error("vision", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun model(name: String) = BaseOptions.builder().setModelAssetPath("flutter_assets/assets/models/$name").build()

    private fun classes(bitmap: Bitmap, w: Int, h: Int): ByteArray {
        val seg = clothes ?: ImageSegmenter.createFromOptions(
            activity,
            ImageSegmenter.ImageSegmenterOptions.builder()
                .setBaseOptions(model("selfie_multiclass_256x256.tflite"))
                .setRunningMode(RunningMode.IMAGE)
                .setOutputCategoryMask(true)
                .setOutputConfidenceMasks(false)
                .build(),
        ).also { clothes = it }
        val mask = seg.segment(BitmapImageBuilder(bitmap).build()).categoryMask().get()
        val b = ByteBufferExtractor.extract(mask)
        return resample(mask.width, mask.height, w, h) { b.get(it).toInt() and 255 }
    }

    private fun subject(bitmap: Bitmap, w: Int, h: Int, atX: Float, atY: Float): ByteArray {
        val seg = objects ?: InteractiveSegmenter.createFromOptions(
            activity,
            InteractiveSegmenterOptions.builder().setBaseOptions(model("interactive_segmentation.task")).build(),
        ).also { objects = it }
        seg.setImage(BitmapImageBuilder(bitmap).build())
        val point = Stroke.builder()
            .setBrushMode(Stroke.BrushMode.POSITIVE)
            .setPoints(listOf(NormalizedKeypoint.create(atX, atY)))
            .setCompleted(true)
            .build()
        val mask = seg.segment(listOf(point))
        val f = ByteBufferExtractor.extract(mask).order(ByteOrder.nativeOrder()).asFloatBuffer()
        return resample(mask.width, mask.height, w, h) { if (f.get(it) > 0.5f) 1 else 0 }
    }

    private fun subjectKit(bitmap: Bitmap, w: Int, h: Int, atX: Float, atY: Float): ByteArray? {
        val found = try {
            Tasks.await(kit.process(InputImage.fromBitmap(bitmap, 0)))
        } catch (e: Exception) { // its model isn't on the phone yet: ask Google Play services for it, once
            if (!kitAsked) {
                kitAsked = true
                ModuleInstall.getClient(activity).installModules(ModuleInstallRequest.newBuilder().addApi(kit).build())
            }
            return null
        }
        // the subject holding that point (the photo's middle, or the finger), else the one whose middle is nearest it
        val cx = (atX * w).toInt().coerceIn(0, w - 1)
        val cy = (atY * h).toInt().coerceIn(0, h - 1)
        val pick = found.subjects.minByOrNull { s ->
            val m = s.confidenceMask
            val holds = m != null && cx >= s.startX && cx < s.startX + s.width && cy >= s.startY && cy < s.startY + s.height &&
                m.get((cy - s.startY) * s.width + cx - s.startX) > 0.5f
            if (holds) -1L else {
                val dx = (s.startX + s.width / 2 - cx).toLong()
                val dy = (s.startY + s.height / 2 - cy).toLong()
                dx * dx + dy * dy
            }
        } ?: return null
        val m = pick.confidenceMask ?: return null
        val out = ByteArray(w * h)
        for (y in 0 until pick.height) {
            for (x in 0 until pick.width) {
                val px = pick.startX + x
                val py = pick.startY + y
                if (px in 0 until w && py in 0 until h && m.get(y * pick.width + x) > 0.5f) out[py * w + px] = 1
            }
        }
        return out
    }

    private val reader by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }

    /**
     * The lines of text in a screenshot, each [text, left, top, right, bottom]; or a word: "fetching" while Google Play
     * services gets the reader (asked for here), "missing" where it can't. The text is never logged: an order page has
     * an address on it.
     */
    private fun text(bitmap: Bitmap): Any {
        val modules = ModuleInstall.getClient(activity)
        try {
            if (!Tasks.await(modules.areModulesAvailable(reader)).areModulesAvailable()) {
                Tasks.await(modules.installModules(ModuleInstallRequest.newBuilder().addApi(reader).build()))
                return "fetching"
            }
        } catch (e: Exception) { // no Play services on this phone, or it says no
            return "missing"
        }
        return Tasks.await(reader.process(InputImage.fromBitmap(bitmap, 0))).textBlocks.flatMap { it.lines }.mapNotNull { l ->
            l.boundingBox?.let { listOf(l.text, it.left, it.top, it.right, it.bottom) }
        }
    }

    /** A mask read at its own size ([get] by index), nearest pixel, out at [w] x [h]. */
    private inline fun resample(mw: Int, mh: Int, w: Int, h: Int, get: (Int) -> Int): ByteArray {
        val out = ByteArray(w * h)
        for (y in 0 until h) {
            for (x in 0 until w) out[y * w + x] = get(y * mh / h * mw + x * mw / w).toByte()
        }
        return out
    }
}
