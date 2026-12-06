package dev.ezpod.pod

import android.annotation.SuppressLint
import android.app.Activity
import android.app.ActivityManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.graphics.Color
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.http.SslError
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/**
 * The whole pod app: a fullscreen, landscape, always-on WebView of the Mac agent's UI at
 * http://localhost:8765 (reached over `adb reverse`). While the agent is unreachable it shows a
 * "Waiting for Mac" screen and polls until the agent answers. Proximity and light readings are
 * pushed into the page as `ezpod:sensor` events.
 */
class MainActivity : Activity(), SensorEventListener {
    companion object {
        const val TAG = "ezpod"
        const val AGENT = "http://localhost:8765"
    }

    private val main = Handler(Looper.getMainLooper())
    private lateinit var web: WebView
    private lateinit var waiting: View
    private lateinit var waitingSub: TextView
    private lateinit var sensors: SensorManager
    private var proximity: Sensor? = null
    private var light: Sensor? = null
    private var pageReady = false
    private var probing = false
    private var lastLux = -1f
    private var lastLuxSent = 0L
    private var lastNear: Boolean? = null

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.attributes = window.attributes.apply {
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
        }
        WebView.setWebContentsDebuggingEnabled(true)

        web = WebView(this).apply {
            setBackgroundColor(Color.BLACK)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.mediaPlaybackRequiresUserGesture = false
            settings.userAgentString = settings.userAgentString + " ezpod-native/1"
            overScrollMode = View.OVER_SCROLL_NEVER
            isVerticalScrollBarEnabled = false
            isHorizontalScrollBarEnabled = false
            addJavascriptInterface(Bridge(), "EzpodNative")
            webViewClient = Client()
        }
        waiting = buildWaiting()

        setContentView(FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(web, FrameLayout.LayoutParams(-1, -1))
            addView(waiting, FrameLayout.LayoutParams(-1, -1))
        })

        sensors = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        proximity = sensors.getDefaultSensor(Sensor.TYPE_PROXIMITY)
        light = sensors.getDefaultSensor(Sensor.TYPE_LIGHT)
        showWaiting("Connecting…")
        probe()
    }

    override fun onResume() {
        super.onResume()
        immersive()
        proximity?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL) }
        light?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL) }
        maybeLockTask()
    }

    override fun onPause() {
        super.onPause()
        sensors.unregisterListener(this)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) immersive()
    }

    // The pod has nowhere to go back to.
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {}

    private fun immersive() {
        window.insetsController?.let {
            it.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
            it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    /** Lock task mode when ezpod is device owner (or allow-listed); otherwise screen pinning is manual. */
    private fun maybeLockTask() {
        val dpm = getSystemService(DevicePolicyManager::class.java)
        val admin = ComponentName(this, AdminReceiver::class.java)
        if (dpm.isDeviceOwnerApp(packageName)) dpm.setLockTaskPackages(admin, arrayOf(packageName))
        val am = getSystemService(ActivityManager::class.java)
        if (dpm.isLockTaskPermitted(packageName) && am.lockTaskModeState == ActivityManager.LOCK_TASK_MODE_NONE) {
            try { startLockTask() } catch (e: Exception) { Log.w(TAG, "lock task: ${e.message}") }
        }
    }

    // ---- connection ----------------------------------------------------------------------------

    /** Poll the agent until it answers, then load the UI. */
    private fun probe() {
        if (probing) return
        probing = true
        thread(name = "probe") {
            var attempt = 0
            while (true) {
                if (reachable()) break
                attempt++
                main.post { showWaiting(if (attempt < 3) "Connecting…" else "Is ezpod running on the Mac and the cable plugged in?") }
                Thread.sleep(if (attempt < 10) 1500L else 3000L)
            }
            main.post {
                probing = false
                Log.i(TAG, "agent reachable, loading UI")
                pageReady = false
                web.loadUrl(AGENT)
            }
        }
    }

    private fun reachable(): Boolean = try {
        val c = URL("$AGENT/").openConnection() as HttpURLConnection
        c.connectTimeout = 1500; c.readTimeout = 1500
        val ok = c.responseCode in 200..399
        c.disconnect(); ok
    } catch (_: Exception) { false }

    private inner class Client : WebViewClient() {
        override fun onPageFinished(view: WebView, url: String) {
            if (url.startsWith(AGENT) && !probing) {
                pageReady = true
                hideWaiting()
                pushState()
            }
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) {
                Log.w(TAG, "load failed: ${error.description}")
                pageReady = false
                view.loadUrl("about:blank")
                showWaiting("Waiting for the Mac…")
                probe()
            }
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) = handler.cancel()

        // Links to anywhere else stay out of the pod.
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
            !request.url.toString().startsWith(AGENT)
    }

    /** Called by the page when its WebSocket has been down for a while: reload once the agent is back. */
    inner class Bridge {
        @JavascriptInterface fun isNative(): Boolean = true
        @JavascriptInterface fun agentLost() { main.post { if (!probing) { showWaiting("Waiting for the Mac…"); pageReady = false; probe() } } }
        @JavascriptInterface fun log(msg: String) { Log.i(TAG, "web: $msg") }
    }

    // ---- waiting screen ------------------------------------------------------------------------

    private fun buildWaiting(): View {
        val title = TextView(this).apply {
            text = "Waiting for Mac"
            setTextColor(Color.WHITE)
            textSize = 28f
            paint.isFakeBoldText = true
            gravity = Gravity.CENTER
        }
        waitingSub = TextView(this).apply {
            setTextColor(Color.parseColor("#8E8E93"))
            textSize = 16f
            gravity = Gravity.CENTER
            setPadding(0, 24, 0, 0)
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.BLACK)
            addView(title)
            addView(waitingSub)
        }
    }

    private fun showWaiting(sub: String) { waitingSub.text = sub; waiting.visibility = View.VISIBLE }
    private fun hideWaiting() { waiting.visibility = View.GONE }

    // ---- sensors -------------------------------------------------------------------------------

    override fun onSensorChanged(e: SensorEvent) {
        when (e.sensor.type) {
            Sensor.TYPE_PROXIMITY -> {
                val near = e.values[0] < (e.sensor.maximumRange.coerceAtMost(5f))
                if (near != lastNear) { lastNear = near; send("""{"type":"proximity","near":$near}""") }
            }
            Sensor.TYPE_LIGHT -> {
                val lux = e.values[0]
                val now = System.currentTimeMillis()
                // Only meaningful changes, at most every 2 s.
                val changed = lastLux < 0 || kotlin.math.abs(lux - lastLux) > maxOf(3f, lastLux * 0.25f)
                if (changed && now - lastLuxSent > 2000) {
                    lastLux = lux; lastLuxSent = now
                    send("""{"type":"light","lux":${"%.1f".format(java.util.Locale.US, lux)}}""")
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}

    private fun pushState() {
        lastNear?.let { send("""{"type":"proximity","near":$it}""") }
        if (lastLux >= 0) send("""{"type":"light","lux":$lastLux}""")
    }

    private fun send(json: String) {
        Log.d(TAG, "sensor $json")
        if (!pageReady) return
        web.evaluateJavascript("window.dispatchEvent(new CustomEvent('ezpod:sensor',{detail:$json}))", null)
    }
}
