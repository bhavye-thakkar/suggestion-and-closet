package com.closet.closet_rail

import android.app.Activity
import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Answers lib/account_flow.dart ("closet/stores"): which stores have a box here, and opening one. A box is a WebView
 * profile of its own, cookies and storage, for one store; where the phone's WebView has no profiles, one box is shared by
 * all. The boxes are out of Android's backups (res/xml/backup_rules.xml) and nothing of them reaches Dart.
 */
class Stores(private val activity: Activity) {
    private var reply: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) = when (call.method) {
        "boxes" -> result.success(boxes(activity).all.keys.filter { it.startsWith(BOX) }.map { it.removePrefix(BOX) })
        "open" -> {
            reply?.success(null) // one left open before: that one is over
            reply = result
            val intent = Intent(activity, StoreBrowserActivity::class.java)
            for (k in listOf("store", "name", "start", "product", "never", "hidden", "agent")) intent.putExtra(k, call.argument<String>(k))
            intent.putExtra("browse", call.argument<Boolean>("browse") == true)
            intent.putExtra("hosts", call.argument<List<String>>("hosts").orEmpty().toTypedArray())
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, OPEN)
        }
        else -> result.notImplemented()
    }

    /** true when the answer was the store browser's. */
    fun onResult(code: Int, data: Intent?): Boolean {
        if (code != OPEN) return false
        val items = data?.getStringExtra("items")
        reply?.success(if (items == null) null else mapOf("items" to items, "url" to data.getStringExtra("url")))
        reply = null
        return true
    }

    companion object {
        private const val OPEN = 4103
        const val BOX = "box:"
        const val FORGET = "forget"

        /** "box:myntra" → its profile's name; "forget" → the profiles to delete. */
        fun boxes(context: Context) = context.getSharedPreferences("stores", Context.MODE_PRIVATE)!!

        /**
         * Deletes the boxes the owner signed out of. Android can't while one is in use, so this runs at the app's start,
         * before any page opens (they were emptied at the tap already); one that isn't gone yet is tried at the next.
         */
        fun forget(context: Context) {
            val marked = boxes(context).getStringSet(FORGET, null).orEmpty()
            if (marked.isEmpty()) return // the usual start: no WebView is loaded for nothing
            val left = marked.filterTo(HashSet()) {
                try {
                    ProfileStore.getInstance().deleteProfile(it)
                    false
                } catch (e: Throwable) { // in use still, or the WebView is being updated
                    true
                }
            }
            boxes(context).edit().putStringSet(FORGET, left).apply()
        }
    }
}

/**
 * One store's website in its own box. The owner signs in and browses as in any browser; Ambara types, fills, clicks and
 * scrolls nothing, and has no bridge into the page. "Add from this page" ("Show these in Ambara") runs assets/store_reader.js once, on that tap,
 * never on a page for signing in, and closes with the items it found. Only the store's own https pages open here.
 */
class StoreBrowserActivity : Activity() {
    private lateinit var web: WebView
    private lateinit var where: TextView
    private lateinit var says: TextView
    private lateinit var add: Button
    private lateinit var progress: ProgressBar
    private val store by lazy { intent.getStringExtra("store")!! }
    private val name by lazy { intent.getStringExtra("name")!! }
    /** Opened with a want's words: the button shows the page's finds in Ambara; else it adds what was bought or saved. */
    private val browse by lazy { intent.getBooleanExtra("browse", false) }
    private val hosts by lazy { intent.getStringArrayExtra("hosts")!!.toList() }
    private val never by lazy { Regex(intent.getStringExtra("never")!!, RegexOption.IGNORE_CASE) }
    private val alone by lazy { WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE) }
    private val dark by lazy { resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES }
    private val paper by lazy { if (dark) 0xFF0A0A0A.toInt() else Color.WHITE }
    private val ink by lazy { if (dark) 0xFFF2F2F2.toInt() else 0xFF161616.toInt() }
    private val soft by lazy { if (dark) 0xFFB8B8B8.toInt() else 0xFF5A5A5A.toInt() }
    private var asking = false // one look at a time
    private var bad: String? = null // the page that said no, and when
    private var badAt = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val start = intent.getStringExtra("start")
        try {
            if (start == null || !ours(Uri.parse(start))) return finish()
            WebView.setWebContentsDebuggingEnabled(false)
            web = WebView(this)
            box()
        } catch (e: Throwable) { // no WebView on this phone, or it is being updated
            Toast.makeText(this, "$name can’t open here: this phone’s web view isn’t ready.", Toast.LENGTH_LONG).show()
            return finish()
        }
        settle()
        setContentView(page())
        web.loadUrl(start)
    }

    /** This store's own box, made at its first opening; the shared one where the WebView has no profiles. */
    private fun box() {
        val boxes = Stores.boxes(this)
        val key = Stores.BOX + store
        val box = boxes.getString(key, null) ?: (if (alone) "$store-${System.currentTimeMillis()}" else SHARED).also { boxes.edit().putString(key, it).apply() }
        if (alone && box != SHARED) WebViewCompat.setProfile(web, box)
    }

    private val cookies: CookieManager get() = if (alone) WebViewCompat.getProfile(web).cookieManager else CookieManager.getInstance()
    private val storage: WebStorage get() = if (alone) WebViewCompat.getProfile(web).webStorage else WebStorage.getInstance()

    private fun settle() {
        web.settings.apply {
            @Suppress("SetJavaScriptEnabled")
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            @Suppress("DEPRECATION")
            allowFileAccessFromFileURLs = false
            @Suppress("DEPRECATION")
            allowUniversalAccessFromFileURLs = false
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            setGeolocationEnabled(false)
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            if (Build.VERSION.SDK_INT >= 26) safeBrowsingEnabled = true
            // the WebView's own words, and Ambara's: nothing in them pretends to be another browser
            userAgentString = "$userAgentString ${intent.getStringExtra("agent")}"
        }
        // no setDownloadListener: nothing downloads. No file chooser, camera or location: WebChromeClient's own no.
        web.webChromeClient = object : WebChromeClient() {
            override fun onProgressChanged(view: WebView, p: Int) {
                progress.progress = p
                progress.visibility = if (p < 100) View.VISIBLE else View.INVISIBLE
            }
        }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val u = request.url
                // a frame inside the page (a CAPTCHA) may be another host's; it never replaces the page
                if (ours(u) || !request.isForMainFrame && u.scheme == "https") return false
                if (request.isForMainFrame) elsewhere(u)
                return true
            }

            override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
                // got here without asking above (a form that was posted)
                val u = Uri.parse(url)
                if (!ours(u)) {
                    view.stopLoading()
                    return elsewhere(u)
                }
                // (the answer that said no can come before or after this)
                if (url != bad || SystemClock.uptimeMillis() - badAt > 2000) says.visibility = View.GONE
                here(url)
            }

            override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) = here(url)

            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                if (request.isForMainFrame && response.statusCode in NO) say(request, if (browse) "$name didn’t open here. Tap to open it in your browser." else "$name didn’t open here. Share a screenshot instead.")
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) say(request, "$name didn’t load. Check the connection, then open it again.")
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                finish() // the page ran out of memory: Ambara itself goes on
                return true
            }
        }
    }

    private fun ours(u: Uri) = u.scheme == "https" && u.userInfo == null && u.port == -1 && u.host?.lowercase().let { h -> hosts.any { h == it || h?.endsWith(".$it") == true } }

    /** Another site: the phone's browser, https only (never an app's own link). */
    private fun elsewhere(u: Uri) {
        if (u.scheme != "https") return
        try {
            startActivity(Intent(Intent.ACTION_VIEW, u).addCategory(Intent.CATEGORY_BROWSABLE))
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(this, "This phone has no browser.", Toast.LENGTH_SHORT).show()
        }
    }

    /** The line over a page that said no: the page stays, as it may ask the owner something (a CAPTCHA is theirs). */
    private fun say(request: WebResourceRequest, text: String) {
        bad = request.url.toString()
        badAt = SystemClock.uptimeMillis()
        says.text = text
        says.visibility = View.VISIBLE
    }

    private fun canRead(url: String?): Boolean {
        val u = Uri.parse(url ?: return false)
        return ours(u) && !never.containsMatchIn("${u.encodedPath.orEmpty()}?${u.encodedQuery.orEmpty()}#${u.encodedFragment.orEmpty()}")
    }

    private fun here(url: String) {
        where.text = Uri.parse(url).host
        add.isEnabled = canRead(url)
        add.alpha = if (add.isEnabled) 1f else 0.4f
    }

    /** The owner's tap: one look at the page they are on. */
    private fun addFromHere() {
        val url = web.url
        if (asking || !canRead(url)) return
        asking = true
        val look = JSONObject().put("hosts", JSONArray(hosts))
        for (k in listOf("product", "never", "hidden")) look.put(k, intent.getStringExtra(k))
        look.put("list", browse)
        val script = assets.open("store_reader.js").use { it.readBytes().decodeToString() }.trim()
        web.evaluateJavascript("$script($look)") { out ->
            asking = false
            // null: the page isn't ready, or the script met something it couldn't read
            if (out == null || !out.startsWith("[{") || out.length > 100_000) {
                Toast.makeText(this, if (browse) "Nothing to show from here. Scroll until you see the clothes, then tap again." else "No items found here. Open Orders or Wishlist, or share a screenshot.", Toast.LENGTH_LONG).show()
            } else {
                setResult(RESULT_OK, Intent().putExtra("items", out).putExtra("url", url))
                finish()
            }
        }
    }

    private fun askToForget() {
        val title = if (alone) "Sign out of $name?" else "Sign out of all stores?"
        val text = if (alone) "Ambara forgets this sign-in and everything $name kept here. What you added stays." else
            "Ambara forgets every store’s sign-in on this phone. What you added stays."
        AlertDialog.Builder(this, if (dark) android.R.style.Theme_DeviceDefault_Dialog_Alert else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
            .setTitle(title).setMessage(text)
            .setPositiveButton("Sign out and forget") { _, _ -> forget() }
            .setNegativeButton("Cancel", null)
            .show()
    }

    /** Empties the box now; it is deleted at the app's next start (Stores.forget). */
    private fun forget() {
        val boxes = Stores.boxes(this)
        val box = boxes.getString(Stores.BOX + store, null)
        web.stopLoading()
        val jar = cookies // the page is gone by the time it answers
        jar.removeAllCookies { jar.flush() }
        storage.deleteAllData()
        web.clearCache(true)
        web.clearHistory()
        val edit = boxes.edit()
        for (k in boxes.all.keys) if (k.startsWith(Stores.BOX) && (k == Stores.BOX + store || boxes.getString(k, null) == box)) edit.remove(k)
        if (box != null && box != SHARED) edit.putStringSet(Stores.FORGET, boxes.getStringSet(Stores.FORGET, null).orEmpty() + box)
        edit.apply()
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = if (web.canGoBack()) web.goBack() else finish()

    override fun onPause() {
        super.onPause()
        if (!::web.isInitialized) return
        web.onPause()
        runCatching { cookies.flush() } // the box may have failed to open
    }

    override fun onResume() {
        super.onResume()
        if (::web.isInitialized) web.onResume()
    }

    override fun onDestroy() {
        if (::web.isInitialized) web.destroy()
        super.onDestroy()
    }

    // ---- the page around the website ------------------------------------------------------------------

    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()

    private fun text(s: String, sp: Float, colour: Int, bold: Boolean = false) = TextView(this).apply {
        text = s
        setTextColor(colour)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    }

    private fun icon(drawable: Int, label: String, go: () -> Unit) = ImageButton(this).apply {
        setImageResource(drawable)
        imageTintList = ColorStateList.valueOf(ink)
        contentDescription = label
        background = RippleDrawable(ColorStateList.valueOf(soft and 0x33FFFFFF), null, null)
        setOnClickListener { go() }
    }

    private fun button(s: String, filled: Boolean, go: () -> Unit) = Button(this).apply {
        text = s
        isAllCaps = false
        stateListAnimator = null
        setTextColor(if (filled) paper else ink)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        minHeight = dp(48)
        setPadding(dp(18), dp(8), dp(18), dp(8))
        val shape = GradientDrawable().apply {
            cornerRadius = dp(28).toFloat()
            setColor(if (filled) ink else paper)
        }
        background = RippleDrawable(ColorStateList.valueOf(soft and 0x33FFFFFF), shape, null)
        setOnClickListener { go() }
    }

    private fun page(): View {
        where = text(hosts.first(), 12f, soft).apply { maxLines = 1 }
        says = text("", 15f, ink, bold = true).apply {
            setPadding(dp(20), dp(12), dp(20), dp(12))
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
            visibility = View.GONE
            if (browse) setOnClickListener { web.url?.let { elsewhere(Uri.parse(it)) } }
        }
        progress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply { progressTintList = ColorStateList.valueOf(ink) }
        add = button(if (browse) "Show these in Ambara" else "Add from this page", filled = true) { addFromHere() }
        val top = LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(56)
            addView(icon(R.drawable.ic_back, "Back") {
                @Suppress("DEPRECATION")
                onBackPressed()
            }, LinearLayout.LayoutParams(dp(48), dp(48)))
            val names = LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                addView(text("$name in Ambara", 17f, ink, bold = true))
                addView(where)
            }
            addView(names, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            addView(icon(R.drawable.ic_close, "Close $name") { finish() }, LinearLayout.LayoutParams(dp(48), dp(48)))
        }
        // two buttons side by side, or under each other where they don't fit
        val c = resources.configuration
        val stacked = c.screenWidthDp < 400 * c.fontScale
        val bottom = LinearLayout(this).apply {
            orientation = if (stacked) LinearLayout.VERTICAL else LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(8), dp(12), dp(8))
            for (b in listOf(add, button(if (alone) "Sign out and forget" else "Sign out of all stores", filled = false) { askToForget() })) {
                addView(b, LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply { setMargins(dp(4), 0, dp(4), 0) })
            }
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(paper)
            addView(top, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(progress, LinearLayout.LayoutParams(MATCH_PARENT, dp(3)))
            addView(says, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(web, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(bottom, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            // Android 15 draws under the bars and the keyboard: the page keeps clear of them
            ViewCompat.setOnApplyWindowInsetsListener(this) { v, all ->
                val i = all.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout() or WindowInsetsCompat.Type.ime())
                v.setPadding(i.left, i.top, i.right, i.bottom)
                WindowInsetsCompat.CONSUMED
            }
            WindowCompat.getInsetsController(window, this).apply {
                isAppearanceLightStatusBars = !dark
                isAppearanceLightNavigationBars = !dark
            }
        }
    }

    private companion object {
        const val SHARED = "shared"

        /** A main page's answer that means no: the store doesn't want this browser, or asks too much of it. */
        val NO = setOf(403, 429, 430, 451, 503)
    }
}
