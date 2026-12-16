package com.mourato.bravetube

import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * YouTube's TV page in a WebView, with a transparent Flutter view on top for the control bar, loading and
 * error screens. The WebView is a plain sibling below Flutter, not a platform view: Flutter is hidden while
 * it has nothing to show, so video costs no extra drawing on a slow TV.
 *
 * Remote keys never reach Flutter. They are handled here or passed on to the page.
 */
class MainActivity : FlutterActivity() {
    private lateinit var web: WebView
    private lateinit var channel: MethodChannel
    private var state = JSONObject()
    private var failed = false
    private var loaded = false
    private var shows = 0

    private val flutter: View get() = findViewById(FLUTTER_VIEW_ID)

    override fun getBackgroundMode() = BackgroundMode.transparent
    override fun getRenderMode() = RenderMode.texture   // a SurfaceView would always cover the WebView

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bravetube")
        channel.setMethodCallHandler { call, result ->
            // Flutter faded out. Ignore it if something was shown again in the meantime.
            if (call.method == "hidden" && call.arguments == shows) flutter.visibility = View.INVISIBLE
            result.success(null)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WebView.setWebContentsDebuggingEnabled(applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0)
        web = WebView(this).apply {
            setBackgroundColor(Color.BLACK)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            // Without the WebView markers YouTube treats it as a normal TV browser.
            settings.userAgentString = settings.userAgentString.replace("; wv", "").replace("Version/4.0 ", "")
            webViewClient = Client()
        }
        val youtube = setOf("https://www.youtube.com")
        WebViewCompat.addWebMessageListener(web, "bravetube", youtube) { _, message, _, isMainFrame, _ ->
            if (isMainFrame) onState(JSONObject(message.data ?: "{}"))
        }
        for (script in listOf("shields.js", "controls.js")) {
            val code = assets.open(script).bufferedReader().use { it.readText() }
            WebViewCompat.addDocumentStartJavaScript(web, code, youtube)
        }
        findViewById<ViewGroup>(android.R.id.content).addView(web, 0)
        load()
    }

    private fun load() {
        failed = false
        loaded = false
        show("loading")
        web.loadUrl(HOME)
        web.requestFocus()
    }

    private fun show(screen: String) {
        flutter.visibility = View.VISIBLE
        channel.invokeMethod(screen, mapOf("id" to ++shows) + state.keys().asSequence().associateWith { state.get(it) })
    }

    private fun onState(new: JSONObject) {
        if (new.optBoolean("close")) return finish()
        state = new
        if (failed) return
        if (new.optBoolean("playing")) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (!loaded && new.optBoolean("loaded")) {
            loaded = true
            channel.invokeMethod("loaded", mapOf("id" to shows))
        } else if (loaded && flutter.visibility == View.VISIBLE) {
            channel.invokeMethod("state", new.keys().asSequence().associateWith { new.get(it) })
        }
    }

    private fun page(command: String) = web.evaluateJavascript("globalThis.__bravetube?.$command", null)

    private fun toggle() { page("toggle()"); show("bar") }

    /** YouTube's page knows Back as Escape. */
    private fun escape(event: KeyEvent) = web.dispatchKeyEvent(
        KeyEvent(event.downTime, event.eventTime, event.action, KeyEvent.KEYCODE_ESCAPE, event.repeatCount))

    /** Back closes YouTube's open menus one at a time, then the video. */
    private fun stop(tries: Int = 4) {
        if (tries == 0 || !state.optBoolean("watching")) return
        escape(KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_ESCAPE))
        escape(KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_ESCAPE))
        web.postDelayed({ stop(tries - 1) }, 700)
    }

    private fun seek(direction: Int, event: KeyEvent) {
        // Holding the key repeats it about 20 times a second: act on every fifth, in bigger steps over time.
        if (event.repeatCount % 5 != 0) return
        val step = when { event.repeatCount < 10 -> 10; event.repeatCount < 40 -> 30; else -> 60 }
        page("seek(${direction * step})")
        show("bar")
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val down = event.action == KeyEvent.ACTION_DOWN
        val first = down && event.repeatCount == 0
        val key = event.keyCode

        if (failed || !loaded) {
            if (first && key == KeyEvent.KEYCODE_BACK) finish()
            else if (first && failed && (key == KeyEvent.KEYCODE_DPAD_CENTER || key == KeyEvent.KEYCODE_ENTER)) load()
            return key != KeyEvent.KEYCODE_VOLUME_UP && key != KeyEvent.KEYCODE_VOLUME_DOWN && key != KeyEvent.KEYCODE_VOLUME_MUTE
        }
        val watching = state.optBoolean("watching")
        val playing = state.optBoolean("playing")
        val ours = state.optBoolean("ours")
        if (watching) when (key) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK -> { if (first) toggle(); return true }
            KeyEvent.KEYCODE_MEDIA_PLAY -> { if (first && !playing) toggle(); return true }
            KeyEvent.KEYCODE_MEDIA_PAUSE -> { if (first && playing) toggle(); return true }
            KeyEvent.KEYCODE_MEDIA_STOP -> { if (first) stop(); return true }
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> { if (down) seek(1, event); return true }
            KeyEvent.KEYCODE_MEDIA_REWIND -> { if (down) seek(-1, event); return true }
        }
        if (state.optBoolean("bare")) when (key) {
            KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER -> { if (first) toggle(); return true }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { if (down) seek(1, event); return true }
            KeyEvent.KEYCODE_DPAD_LEFT -> { if (down) seek(-1, event); return true }
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN -> if (ours) {
                // YouTube's controls are already open behind our bar: just reveal them.
                if (first) page("menu()")
                return true
            }
            KeyEvent.KEYCODE_BACK -> if (ours) { if (first) stop(); return true }
        }
        if (key == KeyEvent.KEYCODE_BACK) return escape(event)
        return web.dispatchKeyEvent(event) || super.dispatchKeyEvent(event)
    }

    override fun onPause() {
        page("pause()")
        web.onPause()
        CookieManager.getInstance().flush()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        web.onResume()
        web.requestFocus()
    }

    override fun onDestroy() {
        web.destroy()
        super.onDestroy()
    }

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val host = request.url.host ?: return true
            return request.isForMainFrame && !(host.endsWith(".youtube.com") || host.endsWith(".google.com"))
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) fail()
        }

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
            if (request.isForMainFrame) fail()
        }

        private fun fail() {
            failed = true
            show("error")
        }

        // Android kills the page first when the TV runs out of memory. Start over instead of crashing.
        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            recreate()
            return true
        }
    }

    private companion object {
        const val HOME = "https://www.youtube.com/tv"
    }
}
