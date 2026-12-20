#!/bin/bash
set -e
mkdir -p app
cat > app/build.gradle.kts <<'KLV_EOF'
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.umit.kalinklavye"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.umit.kalinklavye"
        minSdk = 24
        targetSdk = 34
        versionCode = (System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 19) + 100
        versionName = "3.9"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    signingConfigs {
        getByName("debug") {
            storeFile = file("kalin-sabit.keystore")
            storePassword = "kalinklavye2026"
            keyAlias = "kalin"
            keyPassword = "kalinklavye2026"
            enableV1Signing = true
            enableV2Signing = true
        }
    }
    buildTypes {
        getByName("debug") {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
KLV_EOF
mkdir -p app/src/main
cat > app/src/main/AndroidManifest.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.VIBRATE" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.INTERNET" />
    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
    </queries>
    <application
        android:label="Kalın Klavye"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher_round"
        android:theme="@android:style/Theme.DeviceDefault.Light.NoActionBar">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <service
            android:name=".KalinKlavyeService"
            android:label="Kalın Klavye"
            android:exported="true"
            android:permission="android.permission.BIND_INPUT_METHOD">
            <intent-filter>
                <action android:name="android.view.InputMethod" />
            </intent-filter>
            <meta-data android:name="android.view.im" android:resource="@xml/method" />
        </service>
        <service
            android:name=".KalinMouseService"
            android:label="Kalın Klavye Mouse İmleci"
            android:exported="true"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service" />
        </service>
    </application>
</manifest>
KLV_EOF
mkdir -p app/src/main/java/com/umit/kalinklavye
cat > app/src/main/java/com/umit/kalinklavye/KalinMouseService.kt <<'KLV_EOF'
package com.umit.kalinklavye

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

class KalinMouseService : AccessibilityService() {
    companion object {
        var instance: KalinMouseService? = null
    }

    private var wm: WindowManager? = null
    private var cursorView: CursorView? = null
    private var lp: WindowManager.LayoutParams? = null
    private val handler = Handler(Looper.getMainLooper())
    private var screenW = 1080
    private var screenH = 2400
    private var curX = 540f
    private var curY = 800f
    private var isTextMode = false

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val dm = resources.displayMetrics
        screenW = dm.widthPixels
        screenH = dm.heightPixels
        curX = screenW / 2f
        curY = screenH * 0.35f
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    override fun onDestroy() {
        hideCursor()
        instance = null
        super.onDestroy()
    }

    private fun dp(x: Float): Int = (x * resources.displayMetrics.density).toInt()

    fun startCursor(startX: Float? = null, startY: Float? = null) {
        handler.post {
            val dm = resources.displayMetrics
            screenW = dm.widthPixels
            screenH = dm.heightPixels
            if (startX != null) curX = startX.coerceIn(0f, screenW.toFloat())
            if (startY != null) curY = startY.coerceIn(0f, screenH.toFloat())
            isTextMode = checkEditableAt(curX.toInt(), curY.toInt())
            if (cursorView == null) {
                val cv = CursorView(this)
                val params = WindowManager.LayoutParams(
                    dp(44f),
                    dp(44f),
                    WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                        WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                        WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                    PixelFormat.TRANSLUCENT
                )
                params.gravity = Gravity.TOP or Gravity.START
                cursorView = cv
                lp = params
                try {
                    wm?.addView(cv, params)
                } catch (_: Exception) {
                    cursorView = null
                }
            }
            updatePosition()
        }
    }

    fun moveBy(dx: Float, dy: Float) {
        handler.post {
            if (cursorView == null) startCursor()
            curX = (curX + dx).coerceIn(4f, (screenW - 4).toFloat())
            curY = (curY + dy).coerceIn(4f, (screenH - 4).toFloat())
            isTextMode = checkEditableAt(curX.toInt(), curY.toInt())
            updatePosition()
        }
    }

    private fun updatePosition() {
        val cv = cursorView ?: return
        val params = lp ?: return
        val off = dp(22f)
        params.x = (curX - off).toInt()
        params.y = (curY - off).toInt()
        cv.textCursor = isTextMode
        cv.invalidate()
        try {
            wm?.updateViewLayout(cv, params)
        } catch (_: Exception) {
        }
    }

    fun clickAndHide() {
        handler.post {
            val x = curX
            val y = curY
            hideCursor()
            handler.postDelayed({
                performTap(x, y)
            }, 40)
        }
    }

    fun hideCursor() {
        handler.post {
            val cv = cursorView
            if (cv != null) {
                try {
                    wm?.removeView(cv)
                } catch (_: Exception) {
                }
            }
            cursorView = null
            lp = null
        }
    }

    private fun performTap(x: Float, y: Float) {
        val path = Path()
        path.moveTo(x, y)
        val stroke = GestureDescription.StrokeDescription(path, 0, 35)
        val gesture = GestureDescription.Builder().addStroke(stroke).build()
        dispatchGesture(gesture, null, null)
    }

    private fun checkEditableAt(x: Int, y: Int): Boolean {
        try {
            val root = rootInActiveWindow ?: return false
            val rect = Rect()
            fun hit(node: AccessibilityNodeInfo?): Boolean {
                if (node == null) return false
                node.getBoundsInScreen(rect)
                if (!rect.contains(x, y)) return false
                for (i in 0 until node.childCount) {
                    if (hit(node.getChild(i))) return true
                }
                return node.isEditable ||
                    (node.className?.toString()?.contains("EditText", ignoreCase = true) == true)
            }
            return hit(root)
        } catch (_: Exception) {
            return false
        }
    }

    private inner class CursorView(ctx: Context) : View(ctx) {
        var textCursor = false
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFFFFFFFF.toInt()
            style = Paint.Style.FILL
        }
        private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFF111111.toInt()
            style = Paint.Style.STROKE
            strokeWidth = 3.5f * resources.displayMetrics.density
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val accentPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFF2563EB.toInt()
            style = Paint.Style.STROKE
            strokeWidth = 2.5f * resources.displayMetrics.density
            strokeCap = Paint.Cap.ROUND
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val cx = width / 2f
            val cy = height / 2f
            val d = resources.displayMetrics.density
            if (textCursor) {
                val halfH = 14f * d
                val capW = 4.5f * d
                strokePaint.color = 0xFFFFFFFF.toInt()
                strokePaint.strokeWidth = 5f * d
                canvas.drawLine(cx, cy - halfH, cx, cy + halfH, strokePaint)
                canvas.drawLine(cx - capW, cy - halfH, cx + capW, cy - halfH, strokePaint)
                canvas.drawLine(cx - capW, cy + halfH, cx + capW, cy + halfH, strokePaint)
                accentPaint.color = 0xFF1D4ED8.toInt()
                accentPaint.strokeWidth = 2.4f * d
                canvas.drawLine(cx, cy - halfH, cx, cy + halfH, accentPaint)
                accentPaint.color = 0xFF1D4ED8.toInt()
                canvas.drawLine(cx - capW, cy - halfH, cx + capW, cy - halfH, accentPaint)
                canvas.drawLine(cx - capW, cy + halfH, cx + capW, cy + halfH, accentPaint)
            } else {
                val p = Path()
                p.moveTo(cx, cy)
                p.lineTo(cx, cy + 20f * d)
                p.lineTo(cx + 5.5f * d, cy + 15.5f * d)
                p.lineTo(cx + 9.5f * d, cy + 23f * d)
                p.lineTo(cx + 12.5f * d, cy + 21.5f * d)
                p.lineTo(cx + 8.5f * d, cy + 14f * d)
                p.lineTo(cx + 15f * d, cy + 14f * d)
                p.close()
                strokePaint.color = 0xFF111111.toInt()
                strokePaint.strokeWidth = 3f * d
                canvas.drawPath(p, fillPaint)
                canvas.drawPath(p, strokePaint)
            }
        }
    }
}
KLV_EOF
cat > app/src/main/java/com/umit/kalinklavye/KalinKlavyeService.kt <<'KLV_EOF'
package com.umit.kalinklavye

import android.Manifest
import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.graphics.RectF
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.inputmethodservice.InputMethodService
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.text.InputType
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.abs

class K(
    val label: String,
    val code: String,
    val w: Float = 1f,
    val special: Boolean = false,
    val long: String? = null,
    val hint: String? = null
)

class MicIconView(ctx: Context) : View(ctx) {
    var color: Int = 0xFFFFFFFF.toInt()
    private val p = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rect = RectF()
    private var anim: ObjectAnimator? = null

    fun setRecording(on: Boolean) {
        anim?.cancel()
        anim = null
        alpha = 1f
        if (on) {
            val a = ObjectAnimator.ofFloat(this, "alpha", 1f, 0.35f)
            a.duration = 650L
            a.repeatCount = ValueAnimator.INFINITE
            a.repeatMode = ValueAnimator.REVERSE
            a.start()
            anim = a
        }
    }

    override fun onDetachedFromWindow() {
        anim?.cancel()
        super.onDetachedFromWindow()
    }

    override fun onDraw(c: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val s = minOf(w, h) * 0.66f
        val cx = w / 2f
        val y0 = h / 2f - s / 2f
        p.color = color
        p.style = Paint.Style.FILL
        val cw = s * 0.36f
        val ch = s * 0.58f
        rect.set(cx - cw / 2f, y0, cx + cw / 2f, y0 + ch)
        c.drawRoundRect(rect, cw / 2f, cw / 2f, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = s * 0.075f
        p.strokeCap = Paint.Cap.ROUND
        val r = s * 0.30f
        val ac = y0 + s * 0.40f
        rect.set(cx - r, ac - r, cx + r, ac + r)
        c.drawArc(rect, 0f, 180f, false, p)
        c.drawLine(cx, ac + r, cx, y0 + s * 0.90f, p)
        c.drawLine(cx - s * 0.18f, y0 + s * 0.90f, cx + s * 0.18f, y0 + s * 0.90f, p)
    }
}


class KalinKlavyeService : InputMethodService() {
    private lateinit var prefs: SharedPreferences
    private lateinit var cm: ClipboardManager
    private lateinit var am: AudioManager
    private var vb: Vibrator? = null
    private val handler = Handler(Looper.getMainLooper())
    private val netExec = Executors.newSingleThreadExecutor()

    private var root: LinearLayout? = null
    private var symbols = false
    private var numpad = false
    private var shiftMode = 0 // 0 kapalı, 1 tek harf, 2 caps lock
    private var lastShift = 0L
    private var panel = 0 // 0 tuşlar, 1 emoji, 2 pano, 3 hızlı ayarlar, 4 google, 5 düzenleme, 6 hazır metin, 7 AI paneli, 8 el yazısı
    private var listening = false
    private var micContinuous = false
    private var muted = false
    private var sr: SpeechRecognizer? = null
    private var lastPartialText = ""
    private var micLastActivity = 0L
    private var micHasSpoken = false
    private fun micWaitMs(): Long = prefs.getInt("mic_bekle", 4).coerceIn(2, 12) * 1000L
    private val autoStopSilenceRun = Runnable {
        if (listening) {
            if (lastPartialText.isNotEmpty()) {
                currentInputConnection?.commitText("$lastPartialText ", 1)
                typedBuf.setLength(0)
                lastPartialText = ""
            }
            stopMicCompletely()
        }
    }

    private val clips = ArrayList<String>()
    private val learned = HashMap<String, Int>()
    private var learnedDirty = 0
    private var smart = true
    private var lastCorr: Pair<String, String>? = null
    private var lastClipText: String? = null
    private var lastClipTime = 0L
    private var showClipChip = false

    private val sugViews = ArrayList<TextView>()
    private var sugList: List<String> = emptyList()
    private val netSugCache = HashMap<String, List<String>>()
    private var netSugResults: List<String> = emptyList()
    private var netSugReqId = 0

    private var gList: List<String> = emptyList()
    private var gStatus = ""
    private var gQuery = ""
    private var gReq = 0

    private var aiList: List<String> = emptyList()
    private var aiStatus = ""
    private var aiReq = 0

    private val hwStrokes = ArrayList<ArrayList<Triple<Float, Float, Long>>>()
    private var hwResults: List<String> = emptyList()
    private var hwStatus = ""
    private var hwReq = 0
    private var hwStartTime = 0L
    private var hwCanvasView: HandwritingView? = null
    private var hwCommittedLen = 0
    private val hwRecogRun = Runnable { recognizeHandwriting() }

    private val bigram = HashMap<String, Int>()
    private var autoSpace = false
    private var lastSpaceTime = 0L
    private var micView: View? = null
    private val lang: Int get() = prefs.getInt("dil", 0)

    // Performans için önbelleğe alınan ayarlar ve drawable havuzu
    private var density = 1f
    private var cachedTheme = IntArray(5)
    private var cachedIs3D = true
    private var cachedRadius = 9f
    private var cachedVibOn = true
    private var cachedVibMs = 18L
    private var cachedSoundOn = false
    private var cachedPopupOn = true
    private val drawableCache = HashMap<Long, Drawable>()

    // Tuş basılınca yukarı doğru çıkan büyüteç balonu (Key Popup)
    private var keyPopup: PopupWindow? = null
    private var keyPopupText: TextView? = null
    private val hidePopupRun = Runnable {
        try { keyPopup?.dismiss() } catch (_: Exception) {}
    }

    // Akıllı yazım durumu (IPC çağrısını minimumda tutar)
    private var typedBuf = StringBuilder()

    private val emojis = ("😀 😃 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 😉 😍 🥰 😘 😋 😛 😜 🤪 😎 🤩 🥳 😏 😒 😞 😔 😟 😕 🙁 😣 😖 😫 " +
        "😩 🥺 😢 😭 😤 😠 😡 🤬 🤯 😳 🥵 🥶 😱 😨 😰 😥 😓 🤗 🤔 🤭 🤫 😶 😐 😑 😬 🙄 😯 😦 😧 😮 😲 🥱 😴 " +
        "🤤 😪 😵 🤐 🥴 🤢 🤮 🤧 😷 🤒 🤕 🤑 🤠 😈 👿 💀 👻 👽 🤖 💩 👍 👎 👌 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ " +
        "👏 🙌 👐 🤝 🙏 💪 ❤️ 🧡 💛 💚 💙 💜 🖤 🤍 💔 💕 💞 💯 🔥 ⭐ ✨ 🎉 🎁 ☕ 🍕 🍔 🌹 ☀️ 🌙 ⚡ 🇹🇷").split(" ")

    private val clipListener = ClipboardManager.OnPrimaryClipChangedListener { readClip() }
    private var delCount = 0
    private val repeat = object : Runnable {
        override fun run() {
            delCount++
            if (delCount > 12) {
                // Uzun basılı tutunca kelime kelime hızlanarak sil
                val ic = currentInputConnection
                val b = ic?.getTextBeforeCursor(20, 0)?.toString() ?: ""
                if (b.isNotEmpty()) {
                    var n = 1
                    while (n < b.length && b[b.length - 1 - n].isLetterOrDigit()) n++
                    ic?.deleteSurroundingText(n, 0)
                    typedBuf.setLength(0)
                }
            } else {
                press("DEL", fromRepeat = true)
            }
            val delay = when {
                delCount < 5 -> 30L
                delCount < 12 -> 18L
                else -> 32L
            }
            handler.postDelayed(this, delay)
        }
    }
    private val unmuteRun = Runnable { setMute(false) }

    private val sugDebounceRun = Runnable {
        updateSugNow()
    }

    private val netSugRunnable = Runnable {
        val ic = currentInputConnection ?: return@Runnable
        if (!smart || !prefs.getBoolean("oneri_bar", true) || !prefs.getBoolean("net_tahmin", true)) return@Runnable
        val cw = curWordFast(ic)
        val prev = lastWords(ic, 2)
        val query = if (cw.isNotEmpty()) {
            if (prev.size >= 2) prev[prev.size - 2] + " " + cw else cw
        } else {
            val b = ic.getTextBeforeCursor(32, 0)?.toString() ?: ""
            if (b.endsWith(" ") && prev.isNotEmpty()) prev.last() + " " else ""
        }.trim()
        if (query.length < 2) return@Runnable
        val cacheKey = "$lang:$query"
        val cached = netSugCache[cacheKey]
        if (cached != null) {
            netSugResults = cached
            applySugToViews()
            return@Runnable
        }
        val id = ++netSugReqId
        val hl = if (lang == 0) "tr" else "en"
        netExec.execute {
            try {
                val u = URL(
                    "https://suggestqueries.google.com/complete/search?client=firefox&ie=utf-8&oe=utf-8&hl=" +
                        hl + "&q=" + URLEncoder.encode(query, "UTF-8")
                )
                val c = u.openConnection() as HttpURLConnection
                c.connectTimeout = 2000
                c.readTimeout = 2000
                val s = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                c.disconnect()
                val arr = JSONArray(s).getJSONArray(1)
                val parsed = ArrayList<String>()
                val qLow = query.lowercase(loc())
                val cwLow = cw.lowercase(loc())
                for (i in 0 until arr.length()) {
                    val item = arr.getString(i).trim()
                    val itemLow = item.lowercase(loc())
                    if (cw.isNotEmpty()) {
                        val words = item.split(Regex("\\s+")).filter { it.isNotBlank() }
                        val matchIdx = words.indexOfFirst { it.lowercase(loc()).startsWith(cwLow) && it.length > cw.length }
                        if (matchIdx >= 0) {
                            val cand = words[matchIdx].trim(',', '.', '?', '!', ';', ':', '"', '\'')
                            if (cand.isNotEmpty() && !parsed.any { it.equals(cand, ignoreCase = true) }) {
                                parsed.add(cand)
                            }
                        }
                    } else if (itemLow.startsWith(qLow) && itemLow.length > qLow.length) {
                        val rest = item.substring(query.length).trim()
                        val nextW = rest.split(Regex("\\s+")).firstOrNull()?.trim(',', '.', '?', '!', ';', ':', '"', '\'') ?: ""
                        if (nextW.isNotEmpty() && !parsed.any { it.equals(nextW, ignoreCase = true) }) {
                            parsed.add(nextW)
                        }
                    }
                    if (parsed.size >= 4) break
                }
                handler.post {
                    if (id == netSugReqId) {
                        netSugCache[cacheKey] = parsed
                        if (netSugCache.size > 150) netSugCache.clear()
                        netSugResults = parsed
                        applySugToViews()
                    }
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        density = resources.displayMetrics.density
        prefs = getSharedPreferences("ayar", MODE_PRIVATE)
        cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        vb = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        refreshCache()
        val saved = prefs.getString("pano", "") ?: ""
        clips.addAll(saved.split("\u0001").filter { it.isNotBlank() })
        for (line in (prefs.getString("sozluk", "") ?: "").split("\n")) {
            val i = line.lastIndexOf(':')
            if (i > 0) learned[line.substring(0, i)] = line.substring(i + 1).toIntOrNull() ?: 1
        }
        for (line in (prefs.getString("bigram", "") ?: "").split("\n")) {
            val i = line.lastIndexOf(':')
            if (i > 0) bigram[line.substring(0, i)] = line.substring(i + 1).toIntOrNull() ?: 1
        }
        cm.addPrimaryClipChangedListener(clipListener)
    }

    override fun onDestroy() {
        cm.removePrimaryClipChangedListener(clipListener)
        handler.removeCallbacksAndMessages(null)
        try { keyPopup?.dismiss() } catch (_: Exception) {}
        setMute(false)
        micContinuous = false; sr?.destroy()
        KalinMouseService.instance?.hideCursor()
        super.onDestroy()
    }

    override fun onCreateInputView(): View {
        val r = LinearLayout(this)
        r.orientation = LinearLayout.VERTICAL
        root = r
        build()
        return r
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        refreshCache()
        typedBuf.setLength(0)
        val cls = (info?.inputType ?: 0) and InputType.TYPE_MASK_CLASS
        numpad = cls == InputType.TYPE_CLASS_NUMBER || cls == InputType.TYPE_CLASS_PHONE
        symbols = false
        panel = 0
        if (listening || micContinuous) stopMicCompletely()
        listening = false
        shiftMode = 0
        lastCorr = null
        val v0 = info?.inputType ?: 0
        val vr = v0 and InputType.TYPE_MASK_VARIATION
        val isPassword = vr == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
            vr == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
            vr == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
            vr == InputType.TYPE_NUMBER_VARIATION_PASSWORD
        val respectNoSug = !prefs.getBoolean("her_yerde_tahmin", true) &&
            (v0 and InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS) != 0
        smart = !isPassword && !respectNoSug &&
            (cls == InputType.TYPE_CLASS_TEXT || cls == 0) &&
            vr != InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS &&
            vr != InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS
        handler.removeCallbacks(unmuteRun)
        setMute(false)
        readClip()
        val ic = currentInputConnection
        if (ic != null) autoShift(ic)
        build()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        if (listening || micContinuous) stopMicCompletely()
        handler.removeCallbacks(netSugRunnable)
        handler.removeCallbacks(sugDebounceRun)
        try { keyPopup?.dismiss() } catch (_: Exception) {}
        KalinMouseService.instance?.hideCursor()
        saveLearned()
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int,
        newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        // Kullanıcı metin içinde başka yere dokunduğunda tamponu sıfırla
        if (abs(newSelStart - oldSelStart) > 1) {
            typedBuf.setLength(0)
            scheduleSugUpdate()
        }
    }

    // ---------- önbellek & yardımcılar ----------
    private fun refreshCache() {
        val i = prefs.getInt("tema", 0).coerceIn(0, Temalar.renk.size - 1)
        cachedTheme = if (i == Temalar.renk.size - 1) {
            val night = (resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
                android.content.res.Configuration.UI_MODE_NIGHT_YES
            if (night) Temalar.renk[0] else Temalar.renk[2]
        } else {
            Temalar.renk[i]
        }
        val new3D = prefs.getBoolean("uc_boyut", true)
        val newRad = dp(prefs.getInt("kose", 9)).toFloat()
        if (new3D != cachedIs3D || newRad != cachedRadius) {
            drawableCache.clear()
        }
        cachedIs3D = new3D
        cachedRadius = newRad
        cachedVibOn = prefs.getBoolean("titresim", true)
        cachedVibMs = prefs.getInt("tit_ms", 14).toLong()
        cachedSoundOn = prefs.getBoolean("ses", false)
        cachedPopupOn = prefs.getBoolean("tus_balonu", true)
    }

    private fun bool(k: String, d: Boolean) = prefs.getBoolean(k, d)
    private fun dp(x: Int) = (x * density).toInt()
    private fun dpF(x: Float) = (x * density).toInt()
    private fun up(s: String) = s.uppercase(if (lang == 0) Locale("tr", "TR") else Locale.ENGLISH)
    private fun rebuild() {
        refreshCache()
        handler.post { build() }
    }
    private fun theme(): IntArray = cachedTheme

    private fun lp(w: Float, hdp: Int): LinearLayout.LayoutParams {
        val p = LinearLayout.LayoutParams(0, dp(hdp), w)
        val mx = dpF(0.45f)
        val my = dpF(2.0f)
        p.setMargins(mx, my, mx, my)
        return p
    }

    private fun darken(c: Int, k: Float): Int {
        val r = (((c shr 16) and 0xFF) * (1f - k)).toInt().coerceIn(0, 255)
        val g = (((c shr 8) and 0xFF) * (1f - k)).toInt().coerceIn(0, 255)
        val b = ((c and 0xFF) * (1f - k)).toInt().coerceIn(0, 255)
        return (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    }

    private fun lighten(c: Int, k: Float): Int {
        val r0 = (c shr 16) and 0xFF
        val g0 = (c shr 8) and 0xFF
        val b0 = c and 0xFF
        val r = (r0 + (255 - r0) * k).toInt().coerceIn(0, 255)
        val g = (g0 + (255 - g0) * k).toInt().coerceIn(0, 255)
        val b = (b0 + (255 - b0) * k).toInt().coerceIn(0, 255)
        return (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    }

    private fun withAlpha(c: Int, alpha: Int): Int =
        (alpha.coerceIn(0, 255) shl 24) or (c and 0x00FFFFFF)

    // Önbellekli hızlı 3D şekil üretici (her basışta yeniden obje oluşturmaz -> sıfır kasma)
    private fun shape3D(color: Int, pressed: Boolean = false): Drawable {
        val key = (color.toLong() shl 2) or (if (pressed) 1L else 0L) or (if (cachedIs3D) 2L else 0L)
        drawableCache[key]?.let { return it.constantState?.newDrawable() ?: it }

        val rad = cachedRadius
        val created: Drawable = if (!cachedIs3D) {
            GradientDrawable().apply {
                cornerRadius = rad
                setColor(if (pressed) darken(color, 0.25f) else color)
            }
        } else {
            val deepShadow = GradientDrawable().apply {
                cornerRadius = rad
                setColor(darken(color, 0.58f))
            }
            val body3D = GradientDrawable().apply {
                cornerRadius = rad
                setColor(darken(color, 0.34f))
            }
            val topBevel = GradientDrawable().apply {
                cornerRadius = rad
                setColor(lighten(color, 0.24f))
            }
            val face = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(lighten(color, 0.11f), color, darken(color, 0.08f))
            ).apply {
                cornerRadius = rad
                setStroke(dpF(0.8f), withAlpha(lighten(color, 0.32f), 170))
            }
            LayerDrawable(arrayOf<Drawable>(deepShadow, body3D, topBevel, face)).apply {
                if (pressed) {
                    setLayerInset(1, 0, dpF(2.5f), 0, 0)
                    setLayerInset(2, 0, dpF(2.5f), 0, dpF(1.0f))
                    setLayerInset(3, dpF(0.5f), dpF(3.2f), dpF(0.5f), dpF(1.0f))
                } else {
                    setLayerInset(1, 0, dpF(1.0f), 0, dpF(1.2f))
                    setLayerInset(2, 0, 0, 0, dpF(3.8f))
                    setLayerInset(3, dpF(0.5f), dpF(1.2f), dpF(0.5f), dpF(3.8f))
                }
            }
        }
        drawableCache[key] = created
        return created.constantState?.newDrawable() ?: created
    }

    // ---------- Tuş Üstü Büyüteç Balonu (Yukarı Doğru Belirgin Geri Bildirim) ----------
    private fun showKeyPopup(anchor: View, text: String, t: IntArray) {
        if (!cachedPopupOn || text.isEmpty()) return
        handler.removeCallbacks(hidePopupRun)
        val pw = keyPopup ?: run {
            val tv = TextView(this).apply {
                gravity = Gravity.CENTER
                typeface = Typeface.DEFAULT_BOLD
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
                includeFontPadding = false
            }
            keyPopupText = tv
            PopupWindow(tv, dp(54), dp(64), false).apply {
                isTouchable = false
                elevation = dp(8).toFloat()
                keyPopup = this
            }
        }
        val tv = keyPopupText ?: return
        tv.text = text
        tv.setTextColor(t[2])
        val bg = GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            intArrayOf(lighten(t[4], 0.15f), t[4])
        ).apply {
            cornerRadius = dp(12).toFloat()
            setStroke(dpF(1.5f), 0xCCFFFFFF.toInt())
        }
        tv.background = bg
        tv.setTextColor(0xFFFFFFFF.toInt())

        val loc = IntArray(2)
        anchor.getLocationInWindow(loc)
        val popW = dp(54)
        val popH = dp(64)
        val x = loc[0] + (anchor.width - popW) / 2
        val y = (loc[1] - popH - dp(4)).coerceAtLeast(0)
        try {
            if (pw.isShowing) {
                pw.update(x, y, popW, popH)
            } else {
                pw.showAtLocation(anchor, Gravity.NO_GRAVITY, x, y)
            }
        } catch (_: Exception) {
        }
    }

    private fun hideKeyPopupDelayed(delayMs: Long = 55L) {
        handler.removeCallbacks(hidePopupRun)
        handler.postDelayed(hidePopupRun, delayMs)
    }

    // ---------- pano ----------
    private fun readClip() {
        try {
            val t = cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()?.trim()
            if (!t.isNullOrBlank()) {
                val isNew = clips.firstOrNull() != t
                clips.remove(t)
                clips.add(0, t)
                while (clips.size > 20) clips.removeAt(clips.size - 1)
                saveClips()
                if (isNew || System.currentTimeMillis() - lastClipTime < 120_000L) {
                    lastClipText = t
                    lastClipTime = System.currentTimeMillis()
                    showClipChip = true
                    handler.post { if (panel == 0) build() }
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun saveClips() {
        prefs.edit().putString("pano", clips.joinToString("\u0001")).apply()
    }

    // ---------- orantılı düzen ----------
    private fun layout(): List<List<K>> {
        if (numpad) {
            return listOf(
                listOf(K("1", "1", 1f), K("2", "2", 1f), K("3", "3", 1f), K("+", "+", 0.9f, true)),
                listOf(K("4", "4", 1f), K("5", "5", 1f), K("6", "6", 1f), K("-", "-", 0.9f, true)),
                listOf(K("7", "7", 1f), K("8", "8", 1f), K("9", "9", 1f), K("⌫", "DEL", 0.9f, true)),
                listOf(K("ABC", "NUM_OFF", 1f, true), K("0", "0", 1f), K(",", ",", 0.5f), K(".", ".", 0.5f), K("⏎", "ENTER", 0.9f, true))
            )
        }
        val bottom = listOf(
            K(if (symbols) "ABC" else "?123", "SYM", 1.55f, true, "#SET", "⚙"),
            K(if (lang == 0) "Türkçe · 😊" else "English · 😊", "SPACE", 7.85f, false, "#EMOJI"),
            K(".", ".", 1.35f, false, "#LANG", if (lang == 0) "TR" else "EN"),
            K("⏎", "ENTER", 1.85f, true, "#PANO", "📋")
        )
        if (symbols) {
            return listOf(
                "1234567890".map { K("$it", "$it") },
                listOf("@", "#", "₺", "_", "&", "-", "+", "(", ")", "/").map { K(it, it) },
                listOf("=", "*", "\"", "'", ":", ";", "!", "?", "%").map { K(it, it) } + K("⌫", "DEL", 1.45f, true),
                bottom
            )
        }
        val numRow = bool("rakam_satiri", false)
        val uzun = bool("uzun_rakam", true) && !numRow
        val sembolKisayol = bool("gizli_sembol", true)
        val mouseAktif = bool("mouse_aktif", true)
        val editAktif = bool("edit_aktif", true)

        val hwAktif = bool("elyazisi_aktif", true)
        fun topRowLetters(s: String): List<K> =
            s.mapIndexed { i, c ->
                if (c == 'ğ' && hwAktif) {
                    K("$c", "$c", 1f, false, "#HW", "✍")
                } else {
                    val d = if (uzun && i < 10) "${(i + 1) % 10}" else null
                    K("$c", "$c", 1f, false, d, d)
                }
            }
        val midHints = mapOf(
            'a' to "@", 's' to "#", 'd' to "₺", 'f' to "_", 'g' to "&",
            'h' to "-", 'j' to "+", 'k' to "(", 'l' to ")", 'ş' to "/", 'i' to "'"
        )
        val botHints = mapOf(
            'z' to "*", 'x' to "\"", 'c' to ":", 'v' to ";", 'b' to "!",
            'n' to "?", 'm' to ",", 'ö' to "#MOUSE", 'ç' to "#EDIT"
        )
        fun midRowLetters(s: String): List<K> =
            s.map { c ->
                val h = if (sembolKisayol) midHints[c] else null
                K("$c", "$c", 1f, false, h, h)
            }
        fun botRowLetters(s: String): List<K> =
            s.map { c ->
                when (val h = botHints[c]) {
                    "#MOUSE" -> if (mouseAktif) K("$c", "$c", 1f, false, "#MOUSE", "🖱") else K("$c", "$c")
                    "#EDIT" -> if (editAktif) K("$c", "$c", 1f, false, "#EDIT", "✎") else K("$c", "$c")
                    null -> K("$c", "$c")
                    else -> if (sembolKisayol) K("$c", "$c", 1f, false, h, h) else K("$c", "$c")
                }
            }

        val r1 = if (lang == 0) "qwertyuıopğü" else "qwertyuiop"
        val r2 = if (lang == 0) "asdfghjklşi" else "asdfghjkl"
        val r3 = if (lang == 0) "zxcvbnmöç" else "zxcvbnm"
        val l2 = midRowLetters(r2)
        val row2 = if (lang == 0) l2 else listOf(K("", "PAD", 0.35f)) + l2 + K("", "PAD", 0.35f)
        val shiftLabel = if (shiftMode == 0) "⇧" else if (shiftMode == 1) "⬆" else "⇪"
        val rows = ArrayList<List<K>>()
        if (numRow) rows.add("1234567890".map { K("$it", "$it") })
        rows.add(topRowLetters(r1))
        rows.add(row2)
        // Ç sırasındaki SHIFT ve ⌫ tuşlarını 1.45f yerine 1.02f yaparak z-x-c-v-b-n-m-ö-ç harflerine maksimum genişlik ver!
        rows.add(listOf(K(shiftLabel, "SHIFT", 1.02f, true)) + botRowLetters(r3) + K("⌫", "DEL", 1.02f, true))
        rows.add(bottom)
        return rows
    }

    private fun build() {
        val r = root ?: return
        r.removeAllViews()
        sugViews.clear()
        micView = null
        val t = theme()
        val h = prefs.getInt("yuk", 58)
        r.setBackgroundColor(t[0])
        val extra = (resources.displayMetrics.widthPixels * 0.18f).toInt()
        val one = prefs.getInt("tek_el", 0)
        r.setPadding(dpF(0.5f) + (if (one == 2) extra else 0), dp(3), dpF(0.5f) + (if (one == 1) extra else 0), dp(4))
        if (panel == 1 || panel == 2 || panel == 6) {
            buildPanel(r, t, h)
            return
        }
        if (panel == 3) {
            buildQuick(r, t, h)
            return
        }
        if (panel == 4) {
            buildGoogle(r, t, h)
            return
        }
        if (panel == 5) {
            buildEdit(r, t, h)
            return
        }
        if (panel == 7) {
            buildAi(r, t, h)
            return
        }
        if (panel == 8) {
            buildHandwriting(r, t, h)
            return
        }
        val bold = bool("kalin", true)
        if (bool("oneri_bar", true) || bool("google_ok", true) || bool("ai_aktif", true) || bool("ses_aktif", true)) {
            r.addView(sugBar(t, h))
        }
        for (row in layout()) {
            val lr = LinearLayout(this)
            lr.orientation = LinearLayout.HORIZONTAL
            for (k in row) lr.addView(keyView(k, t, h, bold))
            r.addView(lr, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }
        updateSugNow()
    }

    private fun keyView(k: K, t: IntArray, h: Int, bold: Boolean): View {
        val params = lp(k.w, h)
        if (k.code == "PAD") {
            val v = View(this)
            v.layoutParams = params
            v.visibility = View.INVISIBLE
            return v
        }
        val accent = k.code == "ENTER" || (k.code == "SHIFT" && shiftMode > 0)
        val fill = if (accent) t[4] else if (k.special) t[3] else t[1]
        val textColor = if (accent) 0xFFFFFFFF.toInt() else t[2]

        val box = FrameLayout(this)
        box.layoutParams = params
        box.background = shape3D(fill, false)

        if (!k.hint.isNullOrEmpty() && bool("gizli_etiket", true)) {
            val hint = TextView(this)
            hint.text = k.hint
            hint.gravity = Gravity.TOP or Gravity.END
            hint.includeFontPadding = false
            hint.setPadding(0, dp(1), dp(2), 0)
            hint.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11f)
            hint.typeface = Typeface.DEFAULT_BOLD
            hint.setTextColor(withAlpha(textColor, 135))
            box.addView(
                hint,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT
                )
            )
        }

        val v = TextView(this)
        val letter = k.code.length == 1 && k.code[0].isLetter()
        val dispLabel = if (letter && shiftMode > 0) up(k.label) else k.label
        v.text = dispLabel
        v.gravity = Gravity.CENTER
        v.includeFontPadding = false
        if (cachedIs3D) {
            v.setShadowLayer(dp(2).toFloat(), 0f, dp(1).toFloat(), 0x99000000.toInt())
        }
        v.setPadding(0, if (!k.hint.isNullOrEmpty() && bool("gizli_etiket", true)) dp(4) else 0, 0, dp(3))
        v.setTextColor(textColor)
        val size = when {
            k.code == "SPACE" -> 15f
            k.code == "SYM" -> 15f
            k.special -> 18f
            bold -> 26f
            else -> 22f
        }
        v.setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        if (letter) v.textScaleX = 1.16f
        v.typeface = if (bold) Typeface.create(Typeface.DEFAULT, Typeface.BOLD) else Typeface.DEFAULT
        box.addView(
            v,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )

        val isCharKey = k.code.length == 1 && k.code != " "
        var downX = 0f
        var lastMouseX = 0f
        var lastMouseY = 0f
        var moved = false
        var longDone = false
        var mouseMode = false

        val longRun = Runnable {
            longDone = true
            feedback()
            val hChar = k.hint
            if (hChar != null && !hChar.startsWith("#")) {
                showKeyPopup(box, hChar, t)
            }
            if (isCharKey && k.long == null) {
                currentInputConnection?.deleteSurroundingText(1, 0)
                if (typedBuf.isNotEmpty()) typedBuf.deleteCharAt(typedBuf.length - 1)
            }
            if (k.long == "#MOUSE") {
                hideKeyPopupDelayed(0)
                val ms = KalinMouseService.instance
                if (ms == null) {
                    box.background = shape3D(fill, false)
                    box.translationY = 0f
                    Toast.makeText(
                        this,
                        "Mouse için Erişilebilirlik ayarından 'Kalın Klavye Mouse İmleci'ni aç",
                        Toast.LENGTH_LONG
                    ).show()
                    try {
                        val i = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                    } catch (_: Exception) {
                    }
                } else {
                    mouseMode = true
                    ms.startCursor()
                }
            } else {
                box.background = shape3D(fill, false)
                box.translationY = 0f
                doLong(k.long ?: "")
            }
        }

        box.setOnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    box.alpha = 0.72f
                    if (isCharKey) {
                        val curLabel = if (letter && shiftMode > 0) up(k.label) else k.label
                        showKeyPopup(box, curLabel, t)
                        if (k.long == null) press(k.code)
                    }
                    downX = e.rawX
                    lastMouseX = e.rawX
                    lastMouseY = e.rawY
                    moved = false
                    longDone = false
                    mouseMode = false
                    feedback()
                    if (k.long != null) {
                        handler.postDelayed(longRun, 230)
                    } else if (k.code != "SPACE" && !isCharKey) {
                        if (k.code == "DEL") {
                            delCount = 0
                            press("DEL")
                            handler.postDelayed(repeat, 260)
                        } else {
                            press(k.code)
                        }
                    }
                }
                MotionEvent.ACTION_MOVE -> {
                    if (mouseMode) {
                        val dx = (e.rawX - lastMouseX) * 2.4f
                        val dy = (e.rawY - lastMouseY) * 2.4f
                        lastMouseX = e.rawX
                        lastMouseY = e.rawY
                        KalinMouseService.instance?.moveBy(dx, dy)
                    } else if (k.code == "SPACE" && bool("kaydir_imlec", true)) {
                        val dx = e.rawX - downX
                        if (abs(dx) > dp(14)) {
                            moved = true
                            handler.removeCallbacks(longRun)
                            sendDownUpKeyEvents(if (dx > 0) KeyEvent.KEYCODE_DPAD_RIGHT else KeyEvent.KEYCODE_DPAD_LEFT)
                            typedBuf.setLength(0)
                            downX = e.rawX
                        }
                    }
                }
                MotionEvent.ACTION_UP -> {
                    box.alpha = 1f
                    hideKeyPopupDelayed(35L)
                    handler.removeCallbacks(repeat)
                    handler.removeCallbacks(longRun)
                    if (mouseMode) {
                        mouseMode = false
                        feedback()
                        KalinMouseService.instance?.clickAndHide()
                    } else if ((k.code == "SPACE" && !moved && !longDone) || (k.code != "SPACE" && k.long != null && !longDone)) {
                        press(k.code)
                    } else if (longDone && letter && shiftMode == 1 && !(k.long ?: "#").startsWith("#")) {
                        // Büyük harfte uzun basılıp sembol yazıldıysa tek seferlik shift kapanır
                        shiftMode = 0
                        currentInputConnection?.let { autoShift(it) }
                        rebuild()
                    }
                }
                MotionEvent.ACTION_CANCEL -> {
                    box.alpha = 1f
                    hideKeyPopupDelayed(0L)
                    handler.removeCallbacks(repeat)
                    handler.removeCallbacks(longRun)
                    if (mouseMode) {
                        mouseMode = false
                        KalinMouseService.instance?.hideCursor()
                    }
                }
            }
            true
        }
        return box
    }

    private fun doLong(l: String) {
        when (l) {
            "#SET" -> { panel = 3; rebuild() }
            "#EMOJI" -> { if (bool("emoji_aktif", true)) { panel = 1; rebuild() } }
            "#PANO" -> { if (bool("pano_aktif", true)) { panel = 2; rebuild() } }
            "#EDIT" -> { if (bool("edit_aktif", true)) { panel = 5; rebuild() } }
            "#HW" -> { if (bool("elyazisi_aktif", true)) { openHandwriting() } }
            "#LANG" -> {
                prefs.edit().putInt("dil", 1 - lang).apply()
                typedBuf.setLength(0)
                Toast.makeText(this, if (lang == 0) "Dil: Türkçe" else "Language: English", Toast.LENGTH_SHORT).show()
                rebuild()
            }
            else -> {
                typedBuf.setLength(0)
                currentInputConnection?.commitText(l, 1)
            }
        }
    }

    // ---------- hızlı tuş işleme (minimum IPC, sıfır gecikme) ----------
    private fun autoShift(ic: InputConnection) {
        if (!bool("oto_buyuk", true) || shiftMode == 2 || symbols) return
        val ei = currentInputEditorInfo ?: return
        shiftMode = if (ic.getCursorCapsMode(ei.inputType) != 0) 1 else 0
    }

    private fun press(code: String, fromRepeat: Boolean = false) {
        val ic = currentInputConnection ?: return
        val old = shiftMode
        val lc = lastCorr
        lastCorr = null
        val asp = autoSpace
        autoSpace = false
        var checkShift = false
        var needRebuild = false

        when (code) {
            "DEL" -> {
                if (!fromRepeat) {
                    val sel = ic.getSelectedText(0)
                    if (sel != null && sel.isNotEmpty()) {
                        ic.commitText("", 1)
                        typedBuf.setLength(0)
                        checkShift = true
                    } else if (lc != null && ic.getTextBeforeCursor(lc.second.length + 1, 0)?.toString() == lc.second + " ") {
                        ic.deleteSurroundingText(lc.second.length + 1, 0)
                        ic.commitText(lc.first, 1)
                        typedBuf.clear().append(lc.first)
                        learned[lc.first.lowercase(loc())] = 2
                        learnedDirty++
                        checkShift = true
                    } else {
                        ic.deleteSurroundingText(1, 0)
                        if (typedBuf.isNotEmpty()) typedBuf.deleteCharAt(typedBuf.length - 1)
                        checkShift = true
                    }
                } else {
                    ic.deleteSurroundingText(1, 0)
                    if (typedBuf.isNotEmpty()) typedBuf.deleteCharAt(typedBuf.length - 1)
                }
            }
            "SHIFT" -> {
                val now = System.currentTimeMillis()
                shiftMode = if (shiftMode == 2) 0 else if (shiftMode == 1 && now - lastShift < 400) 2 else if (shiftMode == 1) 0 else 1
                lastShift = now
                needRebuild = true
            }
            "SYM" -> { symbols = !symbols; numpad = false; needRebuild = true }
            "NUM_OFF" -> { numpad = false; symbols = false; needRebuild = true }
            "LANG" -> { prefs.edit().putInt("dil", 1 - lang).apply(); typedBuf.setLength(0); rebuild(); return }
            "EMOJI" -> { panel = 1; rebuild(); return }
            "MIC" -> { toggleMic(); return }
            "SPACE" -> {
                spaceOrCorrect(ic)
                typedBuf.setLength(0)
                checkShift = true
            }
            "ENTER" -> {
                if (listening || micContinuous) {
                    if (lastPartialText.isNotEmpty()) {
                        ic.commitText("$lastPartialText ", 1)
                        lastPartialText = ""
                    }
                    stopMicCompletely()
                }
                val cw = curWordFast(ic)
                if (smart && cw.length >= 2) learn(cw.lowercase(loc()))
                typedBuf.setLength(0)
                val info = currentInputEditorInfo
                val a = if (info != null) info.imeOptions and EditorInfo.IME_MASK_ACTION else EditorInfo.IME_ACTION_NONE
                if (info != null && a != EditorInfo.IME_ACTION_NONE && a != EditorInfo.IME_ACTION_UNSPECIFIED &&
                    (info.imeOptions and EditorInfo.IME_FLAG_NO_ENTER_ACTION) == 0
                ) ic.performEditorAction(a) else sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER)
                checkShift = true
            }
            else -> {
                var s = code
                if (shiftMode > 0 && !symbols && code.length == 1 && code[0].isLetter()) {
                    s = up(code)
                    if (shiftMode == 1) shiftMode = 0
                }
                if (asp && code.length == 1 && ".,!?;:".contains(code)) {
                    if (ic.getTextBeforeCursor(1, 0)?.toString() == " ") ic.deleteSurroundingText(1, 0)
                }
                ic.commitText(s, 1)
                if (s.length == 1 && s[0].isLetter()) {
                    typedBuf.append(s)
                } else {
                    typedBuf.setLength(0)
                    checkShift = true
                }
            }
        }
        if (checkShift && !fromRepeat) autoShift(ic)
        if (needRebuild || shiftMode != old) {
            rebuild()
        } else if (!fromRepeat) {
            scheduleSugUpdate()
        }
    }

    // ---------- yazı düzeltme ve hibrit (yerel + internet) tahmin ----------
    private fun loc() = if (lang == 0) Locale("tr", "TR") else Locale.ENGLISH
    private fun curDict(): List<String> = if (lang == 0) Sozluk.tr else Sozluk.en

    private fun fold(s: String): String {
        val sb = StringBuilder()
        for (c in s) {
            sb.append(
                when (c) {
                    'ç' -> 'c'
                    'ğ' -> 'g'
                    'ı' -> 'i'
                    'ö' -> 'o'
                    'ş' -> 's'
                    'ü' -> 'u'
                    else -> c
                }
            )
        }
        return sb.toString()
    }

    private fun isKnown(w: String): Boolean =
        Sozluk.trSet.contains(w) || Sozluk.enSet.contains(w) || (learned[w] ?: 0) >= 2

    private fun dist1(a: String, b: String): Boolean {
        if (a == b) return true
        val la = a.length
        val lb = b.length
        if (abs(la - lb) > 1) return false
        if (la == lb) {
            var i = 0
            while (i < la && a[i] == b[i]) i++
            if (i == la) return true
            if (a.substring(i + 1) == b.substring(i + 1)) return true
            if (i + 1 < la && a[i] == b[i + 1] && a[i + 1] == b[i] && a.substring(i + 2) == b.substring(i + 2)) return true
            return false
        }
        val s = if (la < lb) a else b
        val l = if (la < lb) b else a
        var i = 0
        while (i < s.length && s[i] == l[i]) i++
        return s.substring(i) == l.substring(i + 1)
    }

    private fun dist2(a: String, b: String): Boolean {
        val la = a.length
        val lb = b.length
        if (abs(la - lb) > 2) return false
        val prev = IntArray(lb + 1) { it }
        val curr = IntArray(lb + 1)
        for (i in 1..la) {
            curr[0] = i
            var rowMin = curr[0]
            for (j in 1..lb) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                val ins = curr[j - 1] + 1
                val del = prev[j] + 1
                val sub = prev[j - 1] + cost
                val m = minOf(ins, del, sub)
                curr[j] = m
                if (m < rowMin) rowMin = m
            }
            if (rowMin > 2) return false
            System.arraycopy(curr, 0, prev, 0, lb + 1)
        }
        return prev[lb] <= 2
    }

    private fun correction(w: String, cap: Boolean): String? {
        val dict = curDict()
        val f = fold(w)
        // 1. Kullanıcının daha önce sık yazdığı (learned) kelimelerde Türkçe karakter/yazım eşleşmesi
        var bestLearned: String? = null
        var bestCnt = 1
        for ((lw, cnt) in learned) {
            if (cnt >= 2 && lw != w && fold(lw) == f && cnt > bestCnt) {
                bestLearned = lw
                bestCnt = cnt
            }
        }
        if (bestLearned != null) return bestLearned

        // 2. Sözlükte birebir ASCII-Türkçe (fold) eşleşmesi (ör: nasilsin -> nasılsın)
        for (d in dict) if (d != w && fold(d) == f) return d

        if (w.length < 3) return null

        // 3. Sözlükte 1 harf hatası / bitişik yer değiştirme (ilk harf farklı olsa bile)
        for (d in dict) {
            if (d.length >= 3 && dist1(w, d)) return d
        }
        // 4. ASCII fold ile 1 harf hatası (ör: tesekur -> teşekkür)
        for (d in dict) {
            if (d.length >= 3 && dist1(f, fold(d))) return d
        }
        // 5. Uzun kelimelerde (5+ harf) 2 harf hatası toleransı
        if (w.length >= 5) {
            for (d in dict) {
                if (d.length >= 5 && d[0] == w[0] && dist2(f, fold(d))) return d
            }
        }
        // 6. Canlı Google önerisi geldiyse ve çok yakınsa onu kullan
        for (ns in netSugResults) {
            val nLow = ns.lowercase(loc())
            if (nLow != w && (fold(nLow) == f || (w.length >= 4 && dist1(f, fold(nLow))))) {
                return ns
            }
        }
        return null
    }

    private fun matchCase(orig: String, cand: String): String =
        if (orig.isNotEmpty() && orig[0].isUpperCase() && cand.isNotEmpty()) cand.substring(0, 1).uppercase(loc()) + cand.substring(1) else cand

    // Tampon doluysa sıfır IPC ile kelimeyi döner, boşsa cursor'dan okur
    private fun curWordFast(ic: InputConnection): String {
        if (typedBuf.isNotEmpty()) return typedBuf.toString()
        val b = ic.getTextBeforeCursor(24, 0)?.toString() ?: return ""
        var i = b.length
        while (i > 0 && b[i - 1].isLetter()) i--
        if (i > 0 && (b[i - 1] == '\'' || b[i - 1] == '’' || b[i - 1].isDigit())) return ""
        val w = b.substring(i)
        if (w.isNotEmpty()) typedBuf.append(w)
        return w
    }

    private fun learn(w: String) {
        learned[w] = (learned[w] ?: 0) + 1
        learnedDirty++
        if (learnedDirty >= 12) saveLearned()
    }

    private fun saveLearned() {
        if (learnedDirty == 0) return
        learnedDirty = 0
        val top = learned.entries.sortedByDescending { it.value }.take(600)
        val bt = bigram.entries.sortedByDescending { it.value }.take(800)
        prefs.edit()
            .putString("sozluk", top.joinToString("\n") { it.key + ":" + it.value })
            .putString("bigram", bt.joinToString("\n") { it.key + ":" + it.value })
            .apply()
    }

    private fun suggestLocal(p: String): List<String> {
        if (p.isEmpty()) return emptyList()
        val lw = p.lowercase(loc())
        val out = LinkedHashSet<String>()
        if (!isKnown(lw) && lw.length >= 2 && bool("oto_duzelt", true)) {
            val c = correction(lw, p[0].isUpperCase())
            if (c != null) out.add(c)
        }
        val pre = learned.entries.filter { it.key.startsWith(lw) && it.key != lw && it.value >= 2 }
            .sortedByDescending { it.value }.map { it.key }
        for (w in pre) if (out.size < 3) out.add(w)
        for (d in curDict()) {
            if (out.size >= 3) break
            if (d.startsWith(lw) && d != lw) out.add(d)
        }
        return out.map { matchCase(p, it) }
    }

    private fun scheduleSugUpdate() {
        if (sugViews.isEmpty()) return
        handler.removeCallbacks(sugDebounceRun)
        handler.postDelayed(sugDebounceRun, 110L)
    }

    private fun updateSugNow() {
        if (sugViews.isEmpty()) return
        val ic = currentInputConnection
        if (ic == null || !smart || !bool("oneri_bar", true)) {
            sugList = emptyList()
            for (v in sugViews) v.text = ""
            return
        }
        val cw = curWordFast(ic)
        val local = if (cw.isEmpty()) nextWords(ic) else suggestLocal(cw)
        val merged = LinkedHashSet<String>(local)
        if (bool("net_tahmin", true)) {
            for (ns in netSugResults) {
                if (cw.isEmpty() || ns.lowercase(loc()).startsWith(cw.lowercase(loc()))) {
                    merged.add(if (cw.isNotEmpty()) matchCase(cw, ns) else ns)
                }
            }
        }
        sugList = merged.take(3)
        for (i in sugViews.indices) sugViews[i].text = sugList.getOrNull(i) ?: ""
        if (bool("net_tahmin", true)) {
            handler.removeCallbacks(netSugRunnable)
            handler.postDelayed(netSugRunnable, 180)
        }
    }

    private fun applySugToViews() {
        if (sugViews.isEmpty()) return
        val ic = currentInputConnection ?: return
        if (!smart || !bool("oneri_bar", true)) return
        val cw = curWordFast(ic)
        val local = if (cw.isEmpty()) nextWords(ic) else suggestLocal(cw)
        val merged = LinkedHashSet<String>()
        for (ns in netSugResults) {
            if (cw.isEmpty() || ns.lowercase(loc()).startsWith(cw.lowercase(loc()))) {
                merged.add(if (cw.isNotEmpty()) matchCase(cw, ns) else ns)
            }
        }
        for (l in local) merged.add(l)
        sugList = merged.take(3)
        for (i in sugViews.indices) sugViews[i].text = sugList.getOrNull(i) ?: ""
    }

    private fun applySug(i: Int) {
        val s = sugList.getOrNull(i) ?: return
        val ic = currentInputConnection ?: return
        val w = curWordFast(ic)
        ic.deleteSurroundingText(w.length, 0)
        ic.commitText(s + " ", 1)
        typedBuf.setLength(0)
        learn(s.lowercase(loc()))
        autoSpace = true
        learnBigram(ic)
        val old = shiftMode
        autoShift(ic)
        if (old != shiftMode) rebuild() else updateSugNow()
    }

    private fun spaceOrCorrect(ic: InputConnection) {
        val now = System.currentTimeMillis()
        if (bool("cift_bosluk", true) && smart && now - lastSpaceTime < 550) {
            val b = ic.getTextBeforeCursor(2, 0)?.toString() ?: ""
            if (b.length == 2 && b[1] == ' ' && b[0].isLetterOrDigit()) {
                ic.deleteSurroundingText(1, 0)
                ic.commitText(". ", 1)
                lastSpaceTime = 0L
                return
            }
        }
        lastSpaceTime = now
        val w = curWordFast(ic)
        if (smart && w.length >= 2) {
            val lw = w.lowercase(loc())
            if (bool("oto_duzelt", true) && !isKnown(lw) && w != w.uppercase(loc())) {
                val c = correction(lw, w[0].isUpperCase())
                if (c != null) {
                    val fixed = matchCase(w, c)
                    ic.deleteSurroundingText(w.length, 0)
                    ic.commitText(fixed + " ", 1)
                    lastCorr = Pair(w, fixed)
                    learn(c)
                    autoSpace = true
                    learnBigram(ic)
                    return
                }
            }
            learn(lw)
        }
        ic.commitText(" ", 1)
        learnBigram(ic)
    }

    private fun sugBar(t: IntArray, h: Int): View {
        val bh = (h * 0.68f).toInt()
        val lr = LinearLayout(this)
        lr.orientation = LinearLayout.HORIZONTAL
        if (bool("google_ok", true)) lr.addView(chip("G", t, false, 15f) { openGoogle() }, lp(0.72f, bh))
        if (bool("ai_aktif", true)) lr.addView(chip("✨", t, false, 15f) { openAi() }, lp(0.75f, bh))
        val freshClip = showClipChip && !lastClipText.isNullOrBlank() &&
            (System.currentTimeMillis() - lastClipTime < 120_000L)
        if (freshClip && bool("pano_aktif", true)) {
            val preview = "📋 " + (lastClipText ?: "").replace("\n", " ").take(22)
            val cv = chip(preview, t, true, 13.5f) {
                currentInputConnection?.commitText(lastClipText ?: "", 1)
                typedBuf.setLength(0)
                showClipChip = false
                rebuild()
            }
            lr.addView(cv, lp(5.55f, bh))
        } else if (bool("oneri_bar", true)) {
            for (i in 0..2) {
                val v = TextView(this)
                v.gravity = Gravity.CENTER
                v.setTextColor(t[2])
                v.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                v.typeface = Typeface.DEFAULT_BOLD
                v.maxLines = 1
                v.ellipsize = TextUtils.TruncateAt.END
                v.background = shape3D(t[1], false)
                v.setOnClickListener { feedback(); applySug(i) }
                sugViews.add(v)
                lr.addView(v, lp(1.85f, bh))
            }
        } else {
            lr.addView(View(this), lp(5.55f, bh))
        }
        if (bool("ses_aktif", true)) {
            val mv = FrameLayout(this)
            mv.background = shape3D(if (listening) 0xFFE53935.toInt() else t[3], false)
            val icon = MicIconView(this)
            icon.color = if (listening) 0xFFFFFFFF.toInt() else t[2]
            icon.setRecording(listening)
            mv.addView(icon, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
            mv.setOnClickListener { feedback(); toggleMic() }
            mv.setOnLongClickListener { feedback(); panel = 3; rebuild(); true }
            micView = mv
            lr.addView(mv, lp(0.98f, bh))
        }
        return lr
    }

    // ---------- sonraki kelime tahmini ----------
    private fun lastWords(ic: InputConnection, n: Int): List<String> {
        val b = ic.getTextBeforeCursor(60, 0)?.toString() ?: return emptyList()
        return b.split(Regex("[^\\p{L}]+")).filter { it.isNotEmpty() }.takeLast(n).map { it.lowercase(loc()) }
    }

    private fun learnBigram(ic: InputConnection) {
        if (!smart || !bool("sonraki", true)) return
        val w = lastWords(ic, 2)
        if (w.size == 2 && w[1].length >= 2) {
            val k = w[0] + " " + w[1]
            bigram[k] = (bigram[k] ?: 0) + 1
            learnedDirty++
        }
    }

    private fun nextWords(ic: InputConnection): List<String> {
        if (!bool("sonraki", true)) return emptyList()
        val b = ic.getTextBeforeCursor(32, 0)?.toString() ?: return emptyList()
        if (b.isEmpty() || b.endsWith(". ") || b.endsWith("\n")) {
            return if (lang == 0) listOf("Merhaba", "Tamam", "Evet") else listOf("Hello", "Okay", "Yes")
        }
        if (b.length < 2 || b[b.length - 1] != ' ' || !b[b.length - 2].isLetter()) return emptyList()
        val prev = lastWords(ic, 1).firstOrNull() ?: return emptyList()
        val pre = "$prev "
        return bigram.entries.filter { it.key.startsWith(pre) }.sortedByDescending { it.value }
            .map { it.key.substring(pre.length) }.take(3)
    }

    // ---------- Yapay Zeka (AI) Cümle Tamamlama & Düzeltme Paneli ----------
    private fun openAi() {
        panel = 7
        fetchAi(0)
        rebuild()
    }

    private fun fetchAi(mode: Int) {
        val ic = currentInputConnection
        gQuery = if (ic != null) textLine(ic) else ""
        aiList = emptyList()
        val q = gQuery.trim()
        if (q.isEmpty()) {
            aiStatus = "Önce bir kelime veya cümle başlangıcı yaz, sonra ✨ tuşuna bas."
            return
        }
        val apiKey = (prefs.getString("ai_key", "") ?: "").trim()
        val customUrl = (prefs.getString("ai_url", "") ?: "").trim()
        val id = ++aiReq
        aiStatus = "✨ Yapay zeka önerileri hazırlanıyor…"
        netExec.execute {
            val out = ArrayList<String>()
            var st = ""
            try {
                if (apiKey.isNotEmpty()) {
                    val sysPrompt = when (mode) {
                        1 -> "Kullanıcının yazdığı Türkçe veya İngilizce metni imla kurallarına uygun, akıcı ve doğal şekilde yeniden yaz. Sadece 3 farklı alternatif üret, her birini yeni satıra yaz, madde işareti veya açıklama ekleme."
                        2 -> "Kullanıcının yazdığı mesaja verilebilecek 3 kısa, doğal yanıt önerisi üret. Her birini yeni satıra yaz, açıklama ekleme."
                        else -> "Kullanıcının yarım bıraktığı cümleyi veya kelimeyi bağlama uygun şekilde tamamla. 3 farklı doğal devam/tamamlama önerisi üret, her birini yeni satıra tam cümle olarak yaz, numara veya açıklama ekleme."
                    }
                    val textResp = if (customUrl.isNotEmpty()) {
                        val u = URL(customUrl)
                        val c = u.openConnection() as HttpURLConnection
                        c.requestMethod = "POST"
                        c.setRequestProperty("Content-Type", "application/json")
                        c.setRequestProperty("Authorization", "Bearer $apiKey")
                        c.connectTimeout = 8000
                        c.readTimeout = 8000
                        c.doOutput = true
                        val body = JSONObject().apply {
                            put("model", prefs.getString("ai_model", "llama-3.3-70b-versatile") ?: "llama-3.3-70b-versatile")
                            put("messages", JSONArray().apply {
                                put(JSONObject().put("role", "system").put("content", sysPrompt))
                                put(JSONObject().put("role", "user").put("content", q))
                            })
                            put("temperature", 0.6)
                        }
                        c.outputStream.write(body.toString().toByteArray(Charsets.UTF_8))
                        val s = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                        c.disconnect()
                        JSONObject(s).getJSONArray("choices").getJSONObject(0).getJSONObject("message").getString("content")
                    } else {
                        val u = URL("https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=" + URLEncoder.encode(apiKey, "UTF-8"))
                        val c = u.openConnection() as HttpURLConnection
                        c.requestMethod = "POST"
                        c.setRequestProperty("Content-Type", "application/json")
                        c.connectTimeout = 8000
                        c.readTimeout = 8000
                        c.doOutput = true
                        val body = JSONObject().apply {
                            put("contents", JSONArray().apply {
                                put(JSONObject().put("parts", JSONArray().apply {
                                    put(JSONObject().put("text", "$sysPrompt\n\nMetin: $q"))
                                }))
                            })
                        }
                        c.outputStream.write(body.toString().toByteArray(Charsets.UTF_8))
                        val s = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                        c.disconnect()
                        JSONObject(s).getJSONArray("candidates").getJSONObject(0)
                            .getJSONObject("content").getJSONArray("parts").getJSONObject(0).getString("text")
                    }
                    for (line in textResp.split("\n")) {
                        val clean = line.trim().replace(Regex("^[0-9]+[.)\\-]\\s*"), "").replace(Regex("^[*\\-•]\\s*"), "").trim()
                        if (clean.isNotEmpty() && out.size < 4) out.add(clean)
                    }
                } else {
                    val hl = if (lang == 0) "tr" else "en"
                    val u = URL("https://suggestqueries.google.com/complete/search?client=firefox&ie=utf-8&oe=utf-8&hl=" + hl + "&q=" + URLEncoder.encode(q, "UTF-8"))
                    val c = u.openConnection() as HttpURLConnection
                    c.connectTimeout = 4000
                    c.readTimeout = 4000
                    val s = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                    c.disconnect()
                    val arr = JSONArray(s).getJSONArray(1)
                    for (i in 0 until arr.length()) {
                        if (out.size >= 5) break
                        out.add(arr.getString(i))
                    }
                    if (out.isEmpty()) st = "Öneri bulunamadı. Kalın Klavye ayarlarından ücretsiz Gemini API anahtarı eklersen tam yapay zeka cümle tamamlama da açılır."
                }
            } catch (_: Exception) {
                st = "Bağlantı hatası. İnternet bağlantını veya API anahtarını kontrol et."
            }
            handler.post {
                if (id == aiReq) {
                    aiList = out
                    aiStatus = st
                    if (panel == 7) build()
                }
            }
        }
    }

    private fun buildAi(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.80f).toInt()
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅", t, false) { panel = 0; rebuild() }, lp(0.7f, bh))
        top.addView(chip("✨ Tamamla", t, false, 13f) { fetchAi(0); rebuild() }, lp(1.2f, bh))
        top.addView(chip("✍ Düzelt", t, false, 13f) { fetchAi(1); rebuild() }, lp(1.1f, bh))
        top.addView(chip("💬 Yanıt", t, false, 13f) { fetchAi(2); rebuild() }, lp(1.0f, bh))
        r.addView(top)

        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        if (aiStatus.isNotEmpty()) {
            val e = TextView(this)
            e.text = aiStatus
            e.setTextColor(t[2])
            e.setPadding(dp(10), dp(10), dp(10), dp(10))
            col.addView(e)
        }
        for (s in aiList) {
            col.addView(listItem(s, t, {
                val ic = currentInputConnection
                if (ic != null) {
                    ic.deleteSurroundingText(gQuery.length, 0)
                    ic.commitText(s + " ", 1)
                    typedBuf.setLength(0)
                }
                panel = 0
                rebuild()
            }))
        }
        val sv = ScrollView(this)
        sv.addView(col)
        r.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(h * 4)))
    }

    // ---------- El Yazısı (Kalemle Çizerek Yazma) Paneli ----------
    private fun openHandwriting() {
        panel = 8
        hwStrokes.clear()
        hwResults = emptyList()
        hwStatus = "Parmağınla sayı veya kelime çiz (ör: 650 veya sevmek)"
        hwCommittedLen = 0
        hwStartTime = SystemClock.uptimeMillis()
        rebuild()
    }

    private fun clearHandwriting() {
        handler.removeCallbacks(hwRecogRun)
        hwStrokes.clear()
        hwResults = emptyList()
        hwStatus = "Parmağınla sayı veya kelime çiz"
        hwCommittedLen = 0
        hwStartTime = SystemClock.uptimeMillis()
        hwCanvasView?.invalidate()
        rebuild()
    }

    private fun recognizeHandwriting() {
        if (hwStrokes.isEmpty()) return
        val w = (hwCanvasView?.width ?: 900).coerceAtLeast(300)
        val h = (hwCanvasView?.height ?: 400).coerceAtLeast(180)
        val id = ++hwReq
        val langCode = if (lang == 0) "tr" else "en"
        val snapshot = hwStrokes.map { it.toList() }
        netExec.execute {
            try {
                val ink = JSONArray()
                for (st in snapshot) {
                    if (st.isEmpty()) continue
                    val xs = JSONArray()
                    val ys = JSONArray()
                    val ts = JSONArray()
                    for (pt in st) {
                        xs.put(pt.first.toInt())
                        ys.put(pt.second.toInt())
                        ts.put(pt.third.toInt())
                    }
                    val one = JSONArray()
                    one.put(xs)
                    one.put(ys)
                    one.put(ts)
                    ink.put(one)
                }
                val req = JSONObject().apply {
                    put("app_version", 0.4)
                    put("api_level", "537.36")
                    put("device", "android")
                    put("input_type", 0)
                    put("options", "enable_pre_space")
                    put("requests", JSONArray().apply {
                        put(JSONObject().apply {
                            put("writing_guide", JSONObject().apply {
                                put("writing_area_width", w)
                                put("writing_area_height", h)
                            })
                            put("ink", ink)
                            put("language", langCode)
                        })
                    })
                }
                val u = URL("https://inputtools.google.com/request?ime=handwriting&app=mobilesearch&cs=1&oe=UTF-8")
                val c = u.openConnection() as HttpURLConnection
                c.requestMethod = "POST"
                c.setRequestProperty("Content-Type", "application/json")
                c.connectTimeout = 4000
                c.readTimeout = 4000
                c.doOutput = true
                c.outputStream.write(req.toString().toByteArray(Charsets.UTF_8))
                val resp = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                c.disconnect()

                val arr = JSONArray(resp)
                val parsed = ArrayList<String>()
                if (arr.length() >= 2 && arr.getString(0) == "SUCCESS") {
                    val cands = arr.getJSONArray(1).getJSONArray(0).getJSONArray(1)
                    for (i in 0 until cands.length()) {
                        val s = cands.getString(i).trim()
                        if (s.isNotEmpty() && !parsed.contains(s)) parsed.add(s)
                        if (parsed.size >= 4) break
                    }
                }
                handler.post {
                    if (id == hwReq && panel == 8) {
                        hwResults = parsed
                        if (parsed.isNotEmpty()) {
                            val top = parsed[0]
                            hwStatus = ""
                            val ic = currentInputConnection
                            if (ic != null) {
                                if (hwCommittedLen > 0) ic.deleteSurroundingText(hwCommittedLen, 0)
                                ic.commitText(top, 1)
                                hwCommittedLen = top.length
                                typedBuf.setLength(0)
                            }
                        } else {
                            hwStatus = "Tanınamadı, tekrar çiz"
                        }
                        updateHwBarOnly()
                    }
                }
            } catch (_: Exception) {
                handler.post {
                    if (id == hwReq && panel == 8) {
                        hwStatus = "İnternet gerekli (el yazısı tanıma)"
                        updateHwBarOnly()
                    }
                }
            }
        }
    }

    private var hwCandRow: LinearLayout? = null
    private var hwCandTheme: IntArray? = null
    private var hwCandH = 58

    private fun updateHwBarOnly() {
        val row = hwCandRow ?: return
        val t = hwCandTheme ?: theme()
        val bh = (hwCandH * 0.68f).toInt()
        row.removeAllViews()
        if (hwResults.isEmpty()) {
            val info = TextView(this)
            info.text = hwStatus
            info.gravity = Gravity.CENTER
            info.setTextColor(t[2])
            info.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            info.maxLines = 1
            info.ellipsize = TextUtils.TruncateAt.END
            row.addView(info, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(bh)))
        } else {
            for (cand in hwResults.take(3)) {
                row.addView(chip(cand, t, false, 15f) {
                    val ic = currentInputConnection
                    if (ic != null) {
                        if (hwCommittedLen > 0) ic.deleteSurroundingText(hwCommittedLen, 0)
                        ic.commitText(cand, 1)
                        hwCommittedLen = cand.length
                        typedBuf.setLength(0)
                    }
                }, lp(1f, bh))
            }
        }
    }

    private fun buildHandwriting(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.72f).toInt()
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅", t, false) {
            handler.removeCallbacks(hwRecogRun)
            panel = 0
            rebuild()
        }, lp(0.75f, bh))
        top.addView(chip("⌫", t, false) {
            handler.removeCallbacks(hwRecogRun)
            if (hwStrokes.isNotEmpty()) {
                hwStrokes.removeAt(hwStrokes.size - 1)
                hwCanvasView?.invalidate()
                if (hwStrokes.isEmpty()) {
                    if (hwCommittedLen > 0) {
                        currentInputConnection?.deleteSurroundingText(hwCommittedLen, 0)
                        hwCommittedLen = 0
                    }
                    hwResults = emptyList()
                    hwStatus = "Parmağınla sayı veya kelime çiz"
                    updateHwBarOnly()
                } else {
                    handler.postDelayed(hwRecogRun, 250)
                }
            } else {
                press("DEL")
            }
        }, lp(0.85f, bh))
        top.addView(chip("🗑", t, false) { clearHandwriting() }, lp(0.8f, bh))
        top.addView(chip("Boşluk", t, false, 13f) {
            currentInputConnection?.commitText(" ", 1)
            hwCommittedLen = 0
            hwStrokes.clear()
            hwResults = emptyList()
            hwStartTime = SystemClock.uptimeMillis()
            hwCanvasView?.invalidate()
            hwStatus = "Yeni kelime çiz"
            updateHwBarOnly()
        }, lp(1.25f, bh))
        top.addView(chip("⏎", t, true, 16f) {
            hwCommittedLen = 0
            hwStrokes.clear()
            hwResults = emptyList()
            press("ENTER")
        }, lp(0.95f, bh))
        r.addView(top)

        val candRow = LinearLayout(this)
        candRow.orientation = LinearLayout.HORIZONTAL
        hwCandRow = candRow
        hwCandTheme = t
        hwCandH = h
        r.addView(candRow)
        updateHwBarOnly()

        val cv = HandwritingView(this, t)
        hwCanvasView = cv
        val canvasH = dp((h * 3.1f).toInt())
        val p = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, canvasH)
        p.setMargins(dp(3), dp(3), dp(3), dp(3))
        r.addView(cv, p)
    }

    private inner class HandwritingView(ctx: Context, private val t: IntArray) : View(ctx) {
        private val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = t[4]
            style = Paint.Style.STROKE
            strokeWidth = 6.5f * density
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        private val guidePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = withAlpha(t[2], 45)
            style = Paint.Style.STROKE
            strokeWidth = 1.5f * density
        }
        private val path = Path()

        init {
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(darken(t[1], 0.12f))
                setStroke(dpF(1.2f), withAlpha(t[2], 65))
            }
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val midY = height * 0.55f
            canvas.drawLine(dp(12).toFloat(), midY, (width - dp(12)).toFloat(), midY, guidePaint)
            for (st in hwStrokes) {
                if (st.isEmpty()) continue
                path.reset()
                path.moveTo(st[0].first, st[0].second)
                for (i in 1 until st.size) {
                    path.lineTo(st[i].first, st[i].second)
                }
                canvas.drawPath(path, linePaint)
            }
        }

        override fun onTouchEvent(e: MotionEvent): Boolean {
            val x = e.x.coerceIn(0f, width.toFloat())
            val y = e.y.coerceIn(0f, height.toFloat())
            val dt = (SystemClock.uptimeMillis() - hwStartTime).coerceAtLeast(0L)
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    handler.removeCallbacks(hwRecogRun)
                    if (hwStrokes.isEmpty()) hwStartTime = SystemClock.uptimeMillis()
                    val st = ArrayList<Triple<Float, Float, Long>>()
                    st.add(Triple(x, y, 0L))
                    hwStrokes.add(st)
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    hwStrokes.lastOrNull()?.add(Triple(x, y, dt))
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    hwStrokes.lastOrNull()?.add(Triple(x, y, dt))
                    invalidate()
                    handler.removeCallbacks(hwRecogRun)
                    handler.postDelayed(hwRecogRun, 420)
                    return true
                }
            }
            return super.onTouchEvent(e)
        }
    }

    // ---------- hazır metin, emoji geçmişi, düzenleme araçları ----------
    private fun snippets(): List<String> =
        (prefs.getString("hazir", "") ?: "").split("\n").filter { it.isNotBlank() }

    private fun addSnippet(c: String) {
        val l = snippets().toMutableList()
        val s = c.replace("\n", " ").trim()
        if (s.isNotEmpty() && !l.contains(s)) l.add(s)
        prefs.edit().putString("hazir", l.joinToString("\n")).apply()
    }

    private fun removeSnippet(c: String) {
        val l = snippets().toMutableList()
        l.remove(c)
        prefs.edit().putString("hazir", l.joinToString("\n")).apply()
    }

    private fun addRecent(e: String) {
        val l = (prefs.getString("son_emoji", "") ?: "").split(" ").filter { it.isNotBlank() && it != e }.toMutableList()
        l.add(0, e)
        prefs.edit().putString("son_emoji", l.take(8).joinToString(" ")).apply()
    }

    private fun act(id: Int) {
        try {
            currentInputConnection?.performContextMenuAction(id)
        } catch (_: Exception) {
        }
    }

    private fun sendKey(code: Int, meta: Int = 0) {
        val ic = currentInputConnection ?: return
        val now = SystemClock.uptimeMillis()
        ic.sendKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_DOWN, code, 0, meta))
        ic.sendKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_UP, code, 0, meta))
    }

    private fun buildEdit(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.80f).toInt()
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅ Klavye", t, false) { panel = 0; rebuild() }, lp(1f, bh))
        top.addView(chip("Tümünü seç", t, false, 14f) { act(android.R.id.selectAll) }, lp(1f, bh))
        r.addView(top)
        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        fun addRow(items: List<Pair<String, () -> Unit>>) {
            val lr = LinearLayout(this)
            lr.orientation = LinearLayout.HORIZONTAL
            for (p in items) lr.addView(chip(p.first, t, false, 14f) { p.second() }, lp(1f, bh))
            col.addView(lr)
        }
        val ctrl = KeyEvent.META_CTRL_ON
        val shf = KeyEvent.META_SHIFT_ON
        addRow(listOf(
            Pair("Kopyala") { act(android.R.id.copy) },
            Pair("Kes") { act(android.R.id.cut) },
            Pair("Yapıştır") { act(android.R.id.paste) }
        ))
        addRow(listOf(
            Pair("↶ Geri al") { act(android.R.id.undo) },
            Pair("↷ İleri al") { act(android.R.id.redo) },
            Pair("⌫ Kelime") { sendKey(KeyEvent.KEYCODE_DEL, ctrl) }
        ))
        addRow(listOf(
            Pair("▲") { sendKey(KeyEvent.KEYCODE_DPAD_UP) },
            Pair("▼") { sendKey(KeyEvent.KEYCODE_DPAD_DOWN) },
            Pair("◀") { sendKey(KeyEvent.KEYCODE_DPAD_LEFT) },
            Pair("▶") { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT) }
        ))
        addRow(listOf(
            Pair("⏮ Başa") { sendKey(KeyEvent.KEYCODE_MOVE_HOME) },
            Pair("Sona ⏭") { sendKey(KeyEvent.KEYCODE_MOVE_END) },
            Pair("◀ Kelime") { sendKey(KeyEvent.KEYCODE_DPAD_LEFT, ctrl) },
            Pair("Kelime ▶") { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT, ctrl) }
        ))
        addRow(listOf(
            Pair("Seç ◀") { sendKey(KeyEvent.KEYCODE_DPAD_LEFT, shf) },
            Pair("Seç ▶") { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT, shf) },
            Pair("Kelime seç ◀") { sendKey(KeyEvent.KEYCODE_DPAD_LEFT, shf or ctrl) },
            Pair("Kelime seç ▶") { sendKey(KeyEvent.KEYCODE_DPAD_RIGHT, shf or ctrl) }
        ))
        val sv = ScrollView(this)
        sv.addView(col)
        r.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(h * 4)))
    }

    // ---------- Google ----------
    private fun textLine(ic: InputConnection): String {
        val b = ic.getTextBeforeCursor(80, 0)?.toString() ?: ""
        val i = b.lastIndexOf('\n')
        return if (i >= 0) b.substring(i + 1) else b
    }

    private fun openGoogle() {
        panel = 4
        fetchGoogle()
        rebuild()
    }

    private fun fetchGoogle() {
        val ic = currentInputConnection
        gQuery = if (ic != null) textLine(ic) else ""
        gList = emptyList()
        val q = gQuery.trim()
        if (q.isEmpty()) {
            gStatus = "Önce bir şeyler yaz, sonra G tuşuna bas."
            return
        }
        gStatus = "Google önerileri yükleniyor…"
        val id = ++gReq
        val hl = if (lang == 0) "tr" else "en"
        netExec.execute {
            var list: List<String> = emptyList()
            var st = ""
            try {
                val u = URL("https://suggestqueries.google.com/complete/search?client=firefox&ie=utf-8&oe=utf-8&hl=" + hl + "&q=" + URLEncoder.encode(q, "UTF-8"))
                val c = u.openConnection() as HttpURLConnection
                c.connectTimeout = 4000
                c.readTimeout = 4000
                val s = c.inputStream.bufferedReader(Charsets.UTF_8).readText()
                val arr = JSONArray(s).getJSONArray(1)
                list = (0 until arr.length()).map { arr.getString(it) }
                if (list.isEmpty()) st = "Öneri bulunamadı"
                c.disconnect()
            } catch (_: Exception) {
                st = "Bağlantı kurulamadı. İnternet var mı?"
            }
            handler.post {
                if (id == gReq) {
                    gList = list
                    gStatus = st
                    if (panel == 4) build()
                }
            }
        }
    }

    private fun openUrl(u: String) {
        if (gQuery.isBlank()) {
            Toast.makeText(this, "Önce bir şeyler yaz", Toast.LENGTH_SHORT).show()
            return
        }
        try {
            val i = Intent(Intent.ACTION_VIEW, Uri.parse(u))
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (_: Exception) {
        }
    }

    private fun buildGoogle(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.80f).toInt()
        val q = URLEncoder.encode(gQuery.trim(), "UTF-8")
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅", t, false) { panel = 0; rebuild() }, lp(0.8f, bh))
        top.addView(chip("🔍 Ara", t, false) { openUrl("https://www.google.com/search?q=" + q) }, lp(1.2f, bh))
        top.addView(chip(if (lang == 0) "🌐 İngilizceye çevir" else "🌐 Türkçeye çevir", t, false, 13f) {
            openUrl("https://translate.google.com/?sl=auto&tl=" + (if (lang == 0) "en" else "tr") + "&text=" + q + "&op=translate")
        }, lp(2f, bh))
        r.addView(top)
        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        if (gStatus.isNotEmpty()) {
            val e = TextView(this)
            e.text = gStatus
            e.setTextColor(t[2])
            e.setPadding(dp(10), dp(10), dp(10), dp(10))
            col.addView(e)
        }
        for (s in gList) {
            col.addView(listItem(s, t, {
                val ic = currentInputConnection
                if (ic != null) {
                    ic.deleteSurroundingText(gQuery.length, 0)
                    ic.commitText(s + " ", 1)
                    typedBuf.setLength(0)
                }
                panel = 0
                rebuild()
            }))
        }
        val sv = ScrollView(this)
        sv.addView(col)
        r.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(h * 4)))
    }

    // ---------- sesle yazma ----------
    private fun setMute(on: Boolean) {
        if (on) {
            if (bool("mic_ses", false) || muted) return
            try {
                if (am.isStreamMute(AudioManager.STREAM_MUSIC)) return
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_MUTE, 0)
                muted = true
            } catch (_: Exception) {
            }
            try {
                am.adjustStreamVolume(AudioManager.STREAM_NOTIFICATION, AudioManager.ADJUST_MUTE, 0)
            } catch (_: Exception) {
            }
        } else if (muted) {
            try {
                am.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_UNMUTE, 0)
            } catch (_: Exception) {
            }
            try {
                am.adjustStreamVolume(AudioManager.STREAM_NOTIFICATION, AudioManager.ADJUST_UNMUTE, 0)
            } catch (_: Exception) {
            }
            muted = false
        }
    }

    private fun stopMicCompletely() {
        micContinuous = false
        listening = false
        handler.removeCallbacks(autoStopSilenceRun)
        try {
            if (lastPartialText.isNotEmpty()) {
                currentInputConnection?.finishComposingText()
                lastPartialText = ""
            }
            sr?.cancel()
        } catch (_: Exception) {
        }
        handler.removeCallbacks(unmuteRun)
        handler.postDelayed(unmuteRun, 250)
        rebuild()
    }

    private fun toggleMic() {
        if (listening) {
            if (lastPartialText.isNotEmpty()) {
                currentInputConnection?.commitText("$lastPartialText ", 1)
                typedBuf.setLength(0)
                lastPartialText = ""
            }
            stopMicCompletely()
            return
        }
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            Toast.makeText(this, "Önce Kalın Klavye uygulamasını açıp mikrofon iznini ver", Toast.LENGTH_LONG).show()
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            Toast.makeText(this, "Bu telefonda ses tanıma servisi yok", Toast.LENGTH_LONG).show()
            return
        }
        handler.removeCallbacks(unmuteRun)
        setMute(true)
        startSpeechSession()
    }

    private fun armMicSilence() {
        handler.removeCallbacks(autoStopSilenceRun)
        val wait = micWaitMs()
        val limit = if (micHasSpoken) wait else wait + 5000L
        val left = limit - (System.currentTimeMillis() - micLastActivity)
        handler.postDelayed(autoStopSilenceRun, if (left < 300L) 300L else left)
    }

    private fun speechIntent(): Intent {
        val wait = micWaitMs()
        return Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, if (lang == 0) "tr-TR" else "en-US")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, wait)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, wait)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS, wait)
        }
    }

    private fun restartSpeech(delayMs: Long = 120L) {
        handler.postDelayed({
            if (micContinuous && listening) {
                try {
                    sr?.startListening(speechIntent())
                } catch (_: Exception) {
                    stopMicCompletely()
                }
            }
        }, delayMs)
    }

    private fun startSpeechSession() {
        lastPartialText = ""
        micContinuous = true
        micHasSpoken = false
        micLastActivity = System.currentTimeMillis()
        val r = sr ?: SpeechRecognizer.createSpeechRecognizer(this).also { sr = it }
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(p: Bundle?) {
                armMicSilence()
            }
            override fun onBeginningOfSpeech() {
                handler.removeCallbacks(autoStopSilenceRun)
                micHasSpoken = true
                micLastActivity = System.currentTimeMillis()
            }
            override fun onRmsChanged(v: Float) {}
            override fun onBufferReceived(b: ByteArray?) {}
            override fun onEndOfSpeech() {
                micLastActivity = System.currentTimeMillis()
                armMicSilence()
            }
            override fun onEvent(t: Int, p: Bundle?) {}
            override fun onPartialResults(p: Bundle?) {
                if (!listening) return
                val partial = p?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                if (!partial.isNullOrBlank() && partial != lastPartialText) {
                    lastPartialText = partial
                    currentInputConnection?.setComposingText(partial, 1)
                    micHasSpoken = true
                    micLastActivity = System.currentTimeMillis()
                    armMicSilence()
                }
            }
            override fun onError(e: Int) {
                if (!listening) return
                if (lastPartialText.isNotEmpty()) {
                    currentInputConnection?.commitText("$lastPartialText ", 1)
                    typedBuf.setLength(0)
                    lastPartialText = ""
                }
                val again = e == SpeechRecognizer.ERROR_NO_MATCH ||
                    e == SpeechRecognizer.ERROR_SPEECH_TIMEOUT ||
                    e == SpeechRecognizer.ERROR_RECOGNIZER_BUSY
                if (micContinuous && again) {
                    armMicSilence()
                    restartSpeech(if (e == SpeechRecognizer.ERROR_RECOGNIZER_BUSY) 300L else 120L)
                } else {
                    stopMicCompletely()
                }
            }
            override fun onResults(res: Bundle?) {
                if (!listening) return
                val text = res?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                val finalStr = if (!text.isNullOrBlank()) text else lastPartialText
                if (finalStr.isNotBlank()) {
                    currentInputConnection?.commitText("$finalStr ", 1)
                    typedBuf.setLength(0)
                    micHasSpoken = true
                    micLastActivity = System.currentTimeMillis()
                } else {
                    currentInputConnection?.finishComposingText()
                }
                lastPartialText = ""
                if (micContinuous) {
                    armMicSilence()
                    restartSpeech()
                } else {
                    stopMicCompletely()
                }
            }
        })
        listening = true
        rebuild()
        armMicSilence()
        try {
            r.startListening(speechIntent())
        } catch (_: Exception) {
            stopMicCompletely()
        }
    }


    private fun feedback() {
        if (cachedVibOn) {
            try {
                vb?.vibrate(VibrationEffect.createOneShot(cachedVibMs, VibrationEffect.DEFAULT_AMPLITUDE))
            } catch (_: Exception) {
            }
        }
        if (cachedSoundOn) {
            try {
                am.playSoundEffect(AudioManager.FX_KEYPRESS_STANDARD)
            } catch (_: Exception) {
            }
        }
    }

    // ---------- paneller ----------
    private fun chip(text: String, t: IntArray, on: Boolean, size: Float = 14f, click: () -> Unit): TextView {
        val v = TextView(this)
        v.text = text
        v.gravity = Gravity.CENTER
        v.setTextColor(if (on) 0xFFFFFFFF.toInt() else t[2])
        v.setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        v.typeface = Typeface.DEFAULT_BOLD
        if (cachedIs3D) {
            v.setShadowLayer(dp(1).toFloat(), 0f, dp(1).toFloat(), 0x80000000.toInt())
        }
        v.background = shape3D(if (on) t[4] else t[3], false)
        v.setOnClickListener { feedback(); click() }
        return v
    }

    private fun title(s: String, t: IntArray): TextView {
        val v = TextView(this)
        v.text = s
        v.setTextColor(t[2])
        v.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
        v.typeface = Typeface.DEFAULT_BOLD
        v.setPadding(dp(4), dp(6), dp(4), dp(2))
        return v
    }

    private fun listItem(text: String, t: IntArray, click: () -> Unit, long: (() -> Unit)? = null): TextView {
        val tv = TextView(this)
        tv.text = text
        tv.maxLines = 2
        tv.ellipsize = TextUtils.TruncateAt.END
        tv.setTextColor(t[2])
        tv.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
        tv.setPadding(dp(10), dp(10), dp(10), dp(10))
        tv.background = shape3D(t[1], false)
        val l = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        l.setMargins(dp(2), dp(2), dp(2), dp(2))
        tv.layoutParams = l
        tv.setOnClickListener { feedback(); click() }
        if (long != null) tv.setOnLongClickListener { long(); true }
        return tv
    }

    private fun buildPanel(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.80f).toInt()
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅", t, false) { panel = 0; rebuild() }, lp(0.7f, bh))
        top.addView(chip("😊", t, panel == 1) { panel = 1; rebuild() }, lp(1f, bh))
        top.addView(chip("📋", t, panel == 2) { panel = 2; rebuild() }, lp(1f, bh))
        top.addView(chip("📝", t, panel == 6) { panel = 6; rebuild() }, lp(1f, bh))
        if (panel == 2) top.addView(chip("🗑", t, false) { clips.clear(); saveClips(); rebuild() }, lp(0.8f, bh))
        r.addView(top)
        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        if (panel == 1) {
            fun cell(e: String): TextView {
                val c = TextView(this)
                c.text = e
                c.gravity = Gravity.CENTER
                c.setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
                c.layoutParams = LinearLayout.LayoutParams(0, dp(42), 1f)
                c.setOnClickListener {
                    feedback()
                    currentInputConnection?.commitText(e, 1)
                    addRecent(e)
                }
                return c
            }
            fun addGrid(list: List<String>) {
                for (row in list.chunked(8)) {
                    val lr = LinearLayout(this)
                    lr.orientation = LinearLayout.HORIZONTAL
                    for (e in row) lr.addView(cell(e))
                    for (i in row.size until 8) lr.addView(View(this), LinearLayout.LayoutParams(0, dp(42), 1f))
                    col.addView(lr)
                }
            }
            val rec = (prefs.getString("son_emoji", "") ?: "").split(" ").filter { it.isNotBlank() }
            if (rec.isNotEmpty()) {
                col.addView(title("Son kullanılanlar", t))
                addGrid(rec)
            }
            col.addView(title("Tüm emojiler", t))
            addGrid(emojis)
        } else if (panel == 2) {
            if (clips.isEmpty()) {
                col.addView(title("Pano boş. Bir yazıyı kopyalayınca burada görünür.", t))
            } else {
                col.addView(title("Uzun basarsan Hazır metinlere eklenir", t))
            }
            for (c in clips) {
                col.addView(listItem(c, t, {
                    currentInputConnection?.commitText(c, 1)
                    panel = 0
                    rebuild()
                }, {
                    addSnippet(c)
                    Toast.makeText(this, "Hazır metne eklendi", Toast.LENGTH_SHORT).show()
                }))
            }
        } else {
            val sn = snippets()
            if (sn.isEmpty()) {
                col.addView(title("Henüz hazır metin yok. Pano geçmişinde bir kayda uzun bas ya da uygulama ayarlarından yaz.", t))
            } else {
                col.addView(title("Dokun: yaz. Uzun bas: sil", t))
            }
            for (s in sn) {
                col.addView(listItem(s, t, {
                    currentInputConnection?.commitText(s, 1)
                    panel = 0
                    rebuild()
                }, {
                    removeSnippet(s)
                    Toast.makeText(this, "Silindi", Toast.LENGTH_SHORT).show()
                    rebuild()
                }))
            }
        }
        val sv = ScrollView(this)
        sv.addView(col)
        r.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(h * 4)))
    }

    private fun buildQuick(r: LinearLayout, t: IntArray, h: Int) {
        val bh = (h * 0.80f).toInt()
        val top = LinearLayout(this)
        top.orientation = LinearLayout.HORIZONTAL
        top.addView(chip("⬅ Klavye", t, false) { panel = 0; rebuild() }, lp(1f, bh))
        top.addView(chip("⚙ Tüm ayarlar", t, false) {
            val i = Intent(this, MainActivity::class.java)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        }, lp(1.4f, bh))
        r.addView(top)

        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        col.addView(title("Tema", t))
        val hs = HorizontalScrollView(this)
        val tr = LinearLayout(this)
        tr.orientation = LinearLayout.HORIZONTAL
        val cur = prefs.getInt("tema", 0)
        for (i in Temalar.adlar.indices) {
            val c = Temalar.renk[i]
            val v = TextView(this)
            v.text = (if (i == cur) "✓ " else "") + Temalar.adlar[i]
            v.gravity = Gravity.CENTER
            v.setTextColor(c[2])
            v.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            v.typeface = Typeface.DEFAULT_BOLD
            v.background = shape3D(c[1], false)
            val p = LinearLayout.LayoutParams(dp(88), dp(42))
            p.setMargins(dp(2), dp(2), dp(2), dp(2))
            v.layoutParams = p
            v.setOnClickListener {
                prefs.edit().putInt("tema", i).apply()
                rebuild()
            }
            tr.addView(v)
        }
        hs.addView(tr)
        col.addView(hs)

        col.addView(title("Tüm Özellik Anahtarları (Aç / Kapat)", t))
        val opts = listOf(
            Triple("Tuş Büyüteç Balonu", "tus_balonu", true),
            Triple("3D Kabartma", "uc_boyut", true),
            Triple("Kalın Yazı", "kalin", true),
            Triple("Canlı İnternet Tahmin", "net_tahmin", true),
            Triple("Her Yerde Tahmin", "her_yerde_tahmin", true),
            Triple("Öneri Çubuğu", "oneri_bar", true),
            Triple("Otomatik Düzeltme", "oto_duzelt", true),
            Triple("Sonraki Kelime", "sonraki", true),
            Triple("Yapay Zeka (✨)", "ai_aktif", true),
            Triple("Google (G Tuşu)", "google_ok", true),
            Triple("Sesle Yazma (mikrofon)", "ses_aktif", true),
            Triple("Mouse İmleci (Ö)", "mouse_aktif", true),
            Triple("Düzenleme Paneli (Ç)", "edit_aktif", true),
            Triple("El Yazısı Paneli (Ğ)", "elyazisi_aktif", true),
            Triple("Gizli Semboller", "gizli_sembol", true),
            Triple("Gizli Etiket Görünümü", "gizli_etiket", true),
            Triple("Uzun Basınca Rakam", "uzun_rakam", true),
            Triple("Üst Rakam Satırı", "rakam_satiri", false),
            Triple("Oto Büyük Harf", "oto_buyuk", true),
            Triple("Çift Boşlukla Nokta", "cift_bosluk", true),
            Triple("Boşluk Kaydır İmleç", "kaydir_imlec", true),
            Triple("Emoji Paneli", "emoji_aktif", true),
            Triple("Pano Geçmişi", "pano_aktif", true),
            Triple("Titreşim", "titresim", true),
            Triple("Tuş Sesi", "ses", false),
            Triple("Mikrofon Bip Sesi", "mic_ses", false)
        )
        for (pair in opts.chunked(2)) {
            val lr = LinearLayout(this)
            lr.orientation = LinearLayout.HORIZONTAL
            for (o in pair) {
                val on = bool(o.second, o.third)
                lr.addView(chip((if (on) "✓ " else "✗ ") + o.first, t, on, 12.5f) {
                    prefs.edit().putBoolean(o.second, !on).apply()
                    rebuild()
                }, lp(1f, 42))
            }
            if (pair.size == 1) lr.addView(View(this), lp(1f, 42))
            col.addView(lr)
        }
        val one = prefs.getInt("tek_el", 0)
        val adlar = listOf("Kapalı", "Sol", "Sağ")
        val lr2 = LinearLayout(this)
        lr2.orientation = LinearLayout.HORIZONTAL
        lr2.addView(chip("Tek el modu: " + adlar[one], t, one != 0, 13f) {
            prefs.edit().putInt("tek_el", (one + 1) % 3).apply()
            rebuild()
        }, lp(1f, 42))
        col.addView(lr2)

        col.addView(title("Tuş yüksekliği", t))
        val lr3 = LinearLayout(this)
        lr3.orientation = LinearLayout.HORIZONTAL
        lr3.addView(chip("−", t, false, 20f) {
            prefs.edit().putInt("yuk", (h - 4).coerceAtLeast(40)).apply()
            rebuild()
        }, lp(1f, 42))
        val lab = TextView(this)
        lab.text = "$h"
        lab.gravity = Gravity.CENTER
        lab.setTextColor(t[2])
        lab.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        lr3.addView(lab, lp(1f, 42))
        lr3.addView(chip("+", t, false, 20f) {
            prefs.edit().putInt("yuk", (h + 4).coerceAtMost(80)).apply()
            rebuild()
        }, lp(1f, 42))
        col.addView(lr3)

        col.addView(title("Mikrofon bekleme süresi (sn)", t))
        val mw = prefs.getInt("mic_bekle", 4)
        val lr4 = LinearLayout(this)
        lr4.orientation = LinearLayout.HORIZONTAL
        lr4.addView(chip("−", t, false, 20f) {
            prefs.edit().putInt("mic_bekle", (mw - 1).coerceAtLeast(2)).apply()
            rebuild()
        }, lp(1f, 42))
        val lab4 = TextView(this)
        lab4.text = "$mw"
        lab4.gravity = Gravity.CENTER
        lab4.setTextColor(t[2])
        lab4.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        lr4.addView(lab4, lp(1f, 42))
        lr4.addView(chip("+", t, false, 20f) {
            prefs.edit().putInt("mic_bekle", (mw + 1).coerceAtMost(12)).apply()
            rebuild()
        }, lp(1f, 42))
        col.addView(lr4)

        val sv = ScrollView(this)
        sv.addView(col)
        r.addView(sv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(h * 4)))
    }
}
KLV_EOF
mkdir -p app/src/main/java/com/umit/kalinklavye
cat > app/src/main/java/com/umit/kalinklavye/MainActivity.kt <<'KLV_EOF'
package com.umit.kalinklavye

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.os.Bundle
import android.provider.Settings
import android.text.Editable
import android.text.TextWatcher
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = getSharedPreferences("ayar", MODE_PRIVATE)
        val d = resources.displayMetrics.density
        fun dp(x: Int) = (x * d).toInt()

        val col = LinearLayout(this)
        col.orientation = LinearLayout.VERTICAL
        col.setPadding(dp(20), dp(24), dp(20), dp(24))

        fun label(s: String, sz: Float = 16f, bold: Boolean = false): TextView {
            val t = TextView(this)
            t.text = s
            t.textSize = sz
            if (bold) t.typeface = Typeface.DEFAULT_BOLD
            t.setPadding(0, dp(14), 0, dp(4))
            return t
        }

        fun button(s: String, onClick: () -> Unit): Button {
            val b = Button(this)
            b.text = s
            b.setOnClickListener { onClick() }
            col.addView(b)
            return b
        }

        fun sw(text: String, key: String, def: Boolean) {
            val s = Switch(this)
            s.text = text
            s.textSize = 16f
            s.isChecked = p.getBoolean(key, def)
            s.setPadding(0, dp(10), 0, dp(10))
            s.setOnCheckedChangeListener { _, c -> p.edit().putBoolean(key, c).apply() }
            col.addView(s)
        }

        fun seek(title: String, key: String, min: Int, max: Int, def: Int) {
            val tv = label(title + ": " + p.getInt(key, def))
            val sb = SeekBar(this)
            sb.max = max - min
            sb.progress = p.getInt(key, def) - min
            sb.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, v: Int, u: Boolean) {
                    p.edit().putInt(key, v + min).apply()
                    tv.text = title + ": " + (v + min)
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
            col.addView(tv)
            col.addView(sb)
        }

        fun inputBox(hintText: String, key: String, lines: Int = 1): EditText {
            val et = EditText(this)
            et.hint = hintText
            et.setText(p.getString(key, ""))
            et.minLines = lines
            et.addTextChangedListener(object : TextWatcher {
                override fun afterTextChanged(s: Editable?) { p.edit().putString(key, s.toString()).apply() }
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            })
            col.addView(et)
            return et
        }

        col.addView(label("Kalın Klavye v3.9 (Sesle Yazma + Sabit İmza)", 26f, true))
        col.addView(label("Sıfır gecikmeli yazma ve hızlanan silme motoru, tuş büyüteç balonu, canlı internet tahmini ve yapay zeka desteği."))

        button("1. Klavyeyi etkinleştir") { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
        button("2. Klavyeyi seç") {
            (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
        }
        button("3. Sesle yazma için mikrofon izni ver") {
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 1)
        }
        button("4. Mouse imleci için Erişilebilirlik izni ver") {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        }

        col.addView(label("Tema ve renk", 18f, true))
        for (i in Temalar.adlar.indices) {
            val b = Button(this)
            b.text = Temalar.adlar[i]
            b.setBackgroundColor(Temalar.renk[i][1])
            b.setTextColor(Temalar.renk[i][2])
            b.setOnClickListener {
                p.edit().putInt("tema", i).apply()
                Toast.makeText(this, "Tema: " + Temalar.adlar[i], Toast.LENGTH_SHORT).show()
            }
            col.addView(b)
        }

        col.addView(label("Görünüm ve Tuş Tepkisi", 18f, true))
        sw("Tuşa basınca yukarı çıkan büyüteç balonu", "tus_balonu", true)
        sw("3D dışa çıkık kabartmalı tuşlar", "uc_boyut", true)
        sw("Kalın ve büyük yazı", "kalin", true)
        sw("Tuş köşelerindeki gizli etiketleri göster", "gizli_etiket", true)
        seek("Tuş yüksekliği", "yuk", 40, 80, 58)
        seek("Tuş köşe yuvarlaklığı", "kose", 0, 20, 9)

        val tekEl = listOf("Kapalı", "Sol el", "Sağ el")
        val bt = button("Tek el modu: " + tekEl[p.getInt("tek_el", 0)]) {}
        bt.setOnClickListener {
            val n = (p.getInt("tek_el", 0) + 1) % 3
            p.edit().putInt("tek_el", n).apply()
            bt.text = "Tek el modu: " + tekEl[n]
        }

        col.addView(label("Tahmin ve Yapay Zeka Özellikleri", 18f, true))
        sw("Kelime öneri çubuğu", "oneri_bar", true)
        sw("Canlı internetten kelime tahmini (Google)", "net_tahmin", true)
        sw("Tüm uygulamalarda tahmin (Gemini dahil)", "her_yerde_tahmin", true)
        sw("Otomatik yazı düzeltme", "oto_duzelt", true)
        sw("Sonraki kelime tahmini (yapay öğrenme)", "sonraki", true)
        sw("Yapay zeka cümle tamamlama tuşu (✨)", "ai_aktif", true)
        sw("Google arama ve çeviri tuşu (G)", "google_ok", true)
        sw("Sesle yazma mikrofon simgesi", "ses_aktif", true)

        col.addView(label("Kısayollar ve Hareketler", 18f, true))
        sw("'Ö' harfine uzun basınca Mouse imleci (🖱)", "mouse_aktif", true)
        sw("'Ç' harfine uzun basınca Metin düzenleme paneli (✎)", "edit_aktif", true)
        sw("'Ğ' harfine uzun basınca El yazısı paneli (✍)", "elyazisi_aktif", true)
        sw("Üst sıra harflere uzun basınca rakam (1-0)", "uzun_rakam", true)
        sw("Üstte ayrı rakam satırı göster", "rakam_satiri", false)
        sw("Orta/alt sıra harflere uzun basınca semboller (@,#,₺...)", "gizli_sembol", true)
        sw("Boşluk tuşunda parmak kaydırınca imleci taşı", "kaydir_imlec", true)
        sw("Cümle başında otomatik büyük harf", "oto_buyuk", true)
        sw("Çift boşluk nokta koysun", "cift_bosluk", true)
        sw("Emoji paneli (boşluk uzun basma)", "emoji_aktif", true)
        sw("Pano geçmişi (Enter uzun basma)", "pano_aktif", true)

        col.addView(label("Ses ve Titreşim", 18f, true))
        sw("Tuş titreşimi", "titresim", true)
        seek("Titreşim şiddeti (ms)", "tit_ms", 5, 50, 14)
        sw("Tuş tıklama sesi", "ses", false)
        sw("Sesle yazarken çıkan uyarı sesi", "mic_ses", false)
        seek("Mikrofon bekleme süresi (sn)", "mic_bekle", 2, 12, 4)

        col.addView(label("Yapay Zeka (AI) Ayarları (İsteğe Bağlı)", 18f, true))
        col.addView(label("Boş bırakırsan ✨ tuşu ücretsiz Google canlı cümle tamamlamayı kullanır. Ücretsiz bir Gemini API anahtarı (AIza...) girersen cümle devamı, yazım düzeltme ve akıllı yanıt üretimi açılır.", 14f))
        inputBox("API Anahtarı (örn. AIza... veya Groq/Worker anahtarı)", "ai_key", 1)
        inputBox("Özel Sunucu URL (Boş bırak = Google Gemini Flash)", "ai_url", 1)
        inputBox("Model adı (Özel URL için, varsayılan: llama-3.3-70b-versatile)", "ai_model", 1)

        col.addView(label("Hazır metinler", 18f, true))
        col.addView(label("Her satır bir metin (adres, IBAN, selam...).", 14f))
        val hz = inputBox("Hazır metinlerini buraya yaz...", "hazir", 4)
        hz.gravity = android.view.Gravity.TOP

        col.addView(label("Deneme alanı", 18f, true))
        val et = EditText(this)
        et.hint = "Buraya yazarak tüm özellikleri test et"
        col.addView(et)

        val sv = ScrollView(this)
        sv.addView(col)
        setContentView(sv)
    }
}
KLV_EOF
mkdir -p app/src/main/java/com/umit/kalinklavye
cat > app/src/main/java/com/umit/kalinklavye/Sozluk.kt <<'KLV_EOF'
package com.umit.kalinklavye

object Sozluk {
    val tr: List<String> = ("ve bir bu da de için ile çok ama ben sen o biz siz onlar var yok evet hayır tamam merhaba selam " +
        "nasılsın nasıl iyi güzel teşekkür teşekkürler sağol lütfen özür rica ederim günaydın akşamlar geceler hoş geldin " +
        "görüşürüz hadi haydi şimdi sonra daha en bugün yarın dün akşam sabah gece gün hafta ay yıl saat zaman şey ne neden " +
        "niye nerede nereye nereden kim kime kimin hangi kaç mı mi mu mü gibi kadar önce çünkü ancak fakat veya ya eğer ise " +
        "bile her hiç bütün bazı birkaç tüm başka diğer yeni eski büyük küçük uzun kısa kötü doğru yanlış hızlı yavaş sıcak " +
        "soğuk açık kapalı iş ev okul araba yol para fiyat işçi usta elektrik elektronik kablo sigorta akım gerilim motor " +
        "pano makine su yemek çay kahve ekmek telefon mesaj arama numara adres isim adım soyadı arkadaş abi abla kardeş anne " +
        "baba aile çocuk bebek eş yardım lazım gerek istiyorum istiyor istedim yapıyorum yapıyor yaptım yapacağım gidiyorum " +
        "geliyorum geldim gittim gidelim gelelim bakalım bakıyorum biliyorum bilmiyorum anlıyorum anladım anlamadım " +
        "düşünüyorum olur olmaz olabilir olacak oldu olmuş değil değilim değiliz değilsin musun misin müsün müsünüz " +
        "görüyorum duyuyorum söylüyorum söyledi dedi diyor demek konuşalım konuşuruz arayacağım ararım yazıyorum yazdım " +
        "yazarım gönderdim gönderiyorum aldım alıyorum verdim veriyorum bekliyorum bekle gel git dur bak gör bil al ver yap " +
        "söyle yaz oku çalış başla bitir bitti başladı tabii tabi belki mutlaka kesinlikle aslında zaten gerçekten sadece " +
        "hemen artık yine tekrar hâlâ henüz galiba herhalde acaba pazartesi salı çarşamba perşembe cuma cumartesi pazar " +
        "ocak şubat mart nisan mayıs haziran temmuz ağustos eylül ekim kasım aralık sıfır iki üç dört beş altı yedi sekiz " +
        "dokuz on yirmi otuz kırk elli yüz bin hayırlı olsun kolay zor önemli geçmiş inşallah maşallah rahatsız tebrikler " +
        "iyiyim kötüyüm yorgunum geldin gidiyoruz neredesin zaman tamamdır peki müsait uygun toplantı vardiya izin rapor " +
        "maaş bordro çalışma mesai nöbet seviyorum sevdim seveceğim sevgi sevgili " +
        "şöyle böyle öyle niçin kaçta nereyi burası şurası orası burada şurada orada gelince gidince yapınca " +
        "ediyorum ediyoruz etmiş ettim edecek ederim edeyim olabilirmiş olmuyor olmadı olacakmış olsunlar " +
        "istiyorsun istiyoruz istemiyorum istemem yapıyorsun yapıyoruz yapmadım yapmıyorum gidiyorsun gidiyoruz " +
        "geliyorsun geliyoruz gelmedi gelmeyecek biliyorsun biliyoruz bilmedi bilmiyor anlıyorsun anladınız " +
        "söyledim söyledin söyleyeceğim konuşuyorum konuştuk arayabilirsin aradım aramadım yazdın yazmadım " +
        "gönder göndereceğim göndermiş baktım bakmadım görürüz gördüm görmedim aldım almadım verdim vermedim " +
        "beklemiyorum bekledim çalışıyorum çalıştım başlamadı bitmedi bitirdim hazırla hazırlanıyor " +
        "hayırlı uğurlu bereketli sıhhatler afiyet afiyetler olsun müsaitim müsait değilim geç kaldım " +
        "yakında birazdan az önce az sonra demin öğlen öğleden akşamüstü geceleyin sabahleyin haftaya " +
        "cumaya yarına dünkü bugünkü yarınki önceki sonraki bütün herkes kimse hiçbir birkaç biraz " +
        "fazla eksik yeterli yetersiz mükemmel harika süper şahane acil önemli gereksiz normal " +
        "fatura ödeme banka havale hesap iban tutar indirim kampanya sipariş kargo teslimat ürün " +
        "ariza arıza bakım onarım montaj kurulum kontrol denetim test ayar sistem program uygulama " +
        "ekran klavye şifre güncelleme sürüm dosya belge resim fotoğraf video müzik ses bağlantı " +
        "internet wifi şebeke çekmiyor açılmıyor kapanıyor yavaş hızlı bozuk çalışıyor çalışmıyor " +
        "evde işte yolda dışarıda içeride yukarıda aşağıda arabada otobüste metroda durakta " +
        "çocuklar eşim annem babam kardeşim arkadaşım abi abla dayı amca teyze hala dede nine " +
        "hoşça kal görüşmek üzere kendine iyi bak selamlar saygılar teşekkürler ediyorum " +
        "merak etme sorun değil sıkıntı yok önemli değil kusura bakma geç oldu uyudum uyanmadım " +
        "acaba neden nasıl neredeydin kimle kiminle beraber birlikte yalnız tek başıma").split(" ").filter { it.isNotBlank() }.distinct()

    val en: List<String> = ("the be to of and a in that have i it for not on with he as you do at this but his by from they we " +
        "say her she or an will my one all would there their what so up out if about who get which go me when make can " +
        "like time no just him know take people into year your good some could them see other than then now look only " +
        "come its over think also back after use two how our work first well way even new want because any these give " +
        "day most us is are was were has had been am does did said very much more here thank thanks please hello hi hey " +
        "yes ok okay sorry welcome morning evening night tomorrow today yesterday where why call message phone number " +
        "address name friend home school car money price meeting help need love great nice sure maybe really still never " +
        "always again soon later right left wrong fast slow hot cold open close start finish send received wait going " +
        "coming doing tell write read").split(" ").filter { it.isNotBlank() }.distinct()

    val trSet: HashSet<String> = tr.toHashSet()
    val enSet: HashSet<String> = en.toHashSet()
}
KLV_EOF
mkdir -p app/src/main/java/com/umit/kalinklavye
cat > app/src/main/java/com/umit/kalinklavye/Temalar.kt <<'KLV_EOF'
package com.umit.kalinklavye

class TemaBilgi(
    val ad: String,
    val kategori: String,
    val bgStart: Int,
    val bgEnd: Int,
    val tus: Int,
    val yazi: Int,
    val ozelTus: Int,
    val vurgu: Int
) {
    fun toIntArray(): IntArray = intArrayOf(bgStart, tus, yazi, ozelTus, vurgu, bgEnd)
}

object Temalar {
    val kategoriler = listOf("Tümü", "Size Özel", "Minimal & Koyu", "Neon & Siber", "Doğa & Deniz", "Uzay & Gece", "Spor", "Kış & Yılbaşı", "Pastel")

    val liste: List<TemaBilgi> = listOf(
        // Size Özel
        TemaBilgi("Koyu Klasik", "Size Özel", 0xFF1B1B1F.toInt(), 0xFF121216.toInt(), 0xFF3A3A42.toInt(), 0xFFFFFFFF.toInt(), 0xFF55555F.toInt(), 0xFF3B82F6.toInt()),
        TemaBilgi("AMOLED Siyah", "Size Özel", 0xFF000000.toInt(), 0xFF000000.toInt(), 0xFF1A1A1A.toInt(), 0xFFFFFFFF.toInt(), 0xFF2E2E2E.toInt(), 0xFF22C55E.toInt()),
        TemaBilgi("Açık Minimal", "Size Özel", 0xFFD8DADF.toInt(), 0xFFC5C9D0.toInt(), 0xFFFFFFFF.toInt(), 0xFF000000.toInt(), 0xFFB8BCC4.toInt(), 0xFF2563EB.toInt()),
        TemaBilgi("Yüksek Kontrast", "Size Özel", 0xFF000000.toInt(), 0xFF000000.toInt(), 0xFF0A0A0A.toInt(), 0xFFFFFF00.toInt(), 0xFF1F1F1F.toInt(), 0xFFFFD600.toInt()),
        TemaBilgi("Otomatik", "Size Özel", 0xFF3A3A42.toInt(), 0xFF25252A.toInt(), 0xFF6B7280.toInt(), 0xFFFFFFFF.toInt(), 0xFF4B5563.toInt(), 0xFF3B82F6.toInt()),
        TemaBilgi("Altın Gece", "Size Özel", 0xFF141312.toInt(), 0xFF2A241A.toInt(), 0xFF2E2922.toInt(), 0xFFFDE68A.toInt(), 0xFF453A26.toInt(), 0xFFF59E0B.toInt()),
        TemaBilgi("Karbon Fiber", "Size Özel", 0xFF171717.toInt(), 0xFF262626.toInt(), 0xFF333333.toInt(), 0xFFE5E5E5.toInt(), 0xFF404040.toInt(), 0xFFEF4444.toInt()),
        TemaBilgi("Gece Mavisi", "Size Özel", 0xFF0D2B52.toInt(), 0xFF071930.toInt(), 0xFF1E5AA8.toInt(), 0xFFFFFFFF.toInt(), 0xFF2F7BD6.toInt(), 0xFFE8590C.toInt()),

        // Minimal & Koyu
        TemaBilgi("Mat Grafit", "Minimal & Koyu", 0xFF1F242D.toInt(), 0xFF14181F.toInt(), 0xFF2E3440.toInt(), 0xFFECEFF4.toInt(), 0xFF3B4252.toInt(), 0xFF88C0D0.toInt()),
        TemaBilgi("Antrasit", "Minimal & Koyu", 0xFF212121.toInt(), 0xFF121212.toInt(), 0xFF373737.toInt(), 0xFFFFFFFF.toInt(), 0xFF484848.toInt(), 0xFF00BCD4.toInt()),
        TemaBilgi("Duman Gri", "Minimal & Koyu", 0xFF2C303A.toInt(), 0xFF1E222A.toInt(), 0xFF3F4552.toInt(), 0xFFF1F5F9.toInt(), 0xFF525A6A.toInt(), 0xFF60A5FA.toInt()),
        TemaBilgi("Obsidyen", "Minimal & Koyu", 0xFF0B0C10.toInt(), 0xFF1F2833.toInt(), 0xFF1F2833.toInt(), 0xFFC5C6C7.toInt(), 0xFF2A3644.toInt(), 0xFF66FCF1.toInt()),
        TemaBilgi("Kahve Koyu", "Minimal & Koyu", 0xFF231815.toInt(), 0xFF160E0C.toInt(), 0xFF3E2723.toInt(), 0xFFEFEBE9.toInt(), 0xFF4E342E.toInt(), 0xFFD7CCC8.toInt()),
        TemaBilgi("Slate Koyu", "Minimal & Koyu", 0xFF0F172A.toInt(), 0xFF1E293B.toInt(), 0xFF334155.toInt(), 0xFFF8FAFC.toInt(), 0xFF475569.toInt(), 0xFF38BDF8.toInt()),
        TemaBilgi("Zümrüt Gölge", "Minimal & Koyu", 0xFF062018.toInt(), 0xFF03120D.toInt(), 0xFF0E3B2D.toInt(), 0xFFECFDF5.toInt(), 0xFF14533F.toInt(), 0xFF10B981.toInt()),
        TemaBilgi("Bordo Gölge", "Minimal & Koyu", 0xFF2A0A12.toInt(), 0xFF18050A.toInt(), 0xFF4A1525.toInt(), 0xFFFFE4E6.toInt(), 0xFF631D32.toInt(), 0xFFF43F5E.toInt()),
        TemaBilgi("Lacivert Mat", "Minimal & Koyu", 0xFF0B132B.toInt(), 0xFF1C2541.toInt(), 0xFF283459.toInt(), 0xFFFFFFFF.toInt(), 0xFF3A506B.toInt(), 0xFF5BC0BE.toInt()),
        TemaBilgi("Kömür Tozu", "Minimal & Koyu", 0xFF18181B.toInt(), 0xFF09090B.toInt(), 0xFF27272A.toInt(), 0xFFFAFAFA.toInt(), 0xFF3F3F46.toInt(), 0xFFA1A1AA.toInt()),
        TemaBilgi("Buzul Beyaz", "Minimal & Koyu", 0xFFEFF6FF.toInt(), 0xFFDBEAFE.toInt(), 0xFFFFFFFF.toInt(), 0xFF1E3A8A.toInt(), 0xFFBFDBFE.toInt(), 0xFF2563EB.toInt()),
        TemaBilgi("Kağıt Krem", "Minimal & Koyu", 0xFFF5F0E6.toInt(), 0xFFEAE2D3.toInt(), 0xFFFFFCF7.toInt(), 0xFF3D352E.toInt(), 0xFFDDD3C2.toInt(), 0xFFB45309.toInt()),

        // Neon & Siber
        TemaBilgi("Siberpunk Pembe", "Neon & Siber", 0xFF1A002A.toInt(), 0xFF3A0057.toInt(), 0xFF2D0A45.toInt(), 0xFFFFE6FF.toInt(), 0xFF4A106E.toInt(), 0xFFFF007F.toInt()),
        TemaBilgi("Neon Mavi", "Neon & Siber", 0xFF040B1A.toInt(), 0xFF0B1E45.toInt(), 0xFF0F2A5C.toInt(), 0xFF00F0FF.toInt(), 0xFF163D85.toInt(), 0xFF00E5FF.toInt()),
        TemaBilgi("Matrix Yeşil", "Neon & Siber", 0xFF000A00.toInt(), 0xFF001F00.toInt(), 0xFF052905.toInt(), 0xFF00FF41.toInt(), 0xFF0A400A.toInt(), 0xFF00C853.toInt()),
        TemaBilgi("Synthwave", "Neon & Siber", 0xFF240046.toInt(), 0xFF7B2CBF.toInt(), 0xFF3C096C.toInt(), 0xFFFFD6FF.toInt(), 0xFF5A189A.toInt(), 0xFFFF5400.toInt()),
        TemaBilgi("Elektrik Mor", "Neon & Siber", 0xFF120024.toInt(), 0xFF2B0054.toInt(), 0xFF3D0C70.toInt(), 0xFFF3E8FF.toInt(), 0xFF521296.toInt(), 0xFFA855F7.toInt()),
        TemaBilgi("Lazer Kırmızı", "Neon & Siber", 0xFF1A0005.toInt(), 0xFF40000D.toInt(), 0xFF330810.toInt(), 0xFFFFCDD2.toInt(), 0xFF520E1A.toInt(), 0xFFFF1744.toInt()),
        TemaBilgi("Asit Limon", "Neon & Siber", 0xFF141A00.toInt(), 0xFF243000.toInt(), 0xFF263305.toInt(), 0xFFCCFF00.toInt(), 0xFF384A0A.toInt(), 0xFFAEEA00.toInt()),
        TemaBilgi("Hologram", "Neon & Siber", 0xFF0F2027.toInt(), 0xFF2C5364.toInt(), 0xFF203A43.toInt(), 0xFFE0F7FA.toInt(), 0xFF2E5463.toInt(), 0xFF00E5FF.toInt()),
        TemaBilgi("Tokyo Gece", "Neon & Siber", 0xFF0D0221.toInt(), 0xFF261447.toInt(), 0xFF1F103A.toInt(), 0xFFFFE5EC.toInt(), 0xFF361C66.toInt(), 0xFFFF006E.toInt()),
        TemaBilgi("Plazma", "Neon & Siber", 0xFF1D0036.toInt(), 0xFF00385E.toInt(), 0xFF27184A.toInt(), 0xFFFFFFFF.toInt(), 0xFF3B266B.toInt(), 0xFF00D4FF.toInt()),

        // Doğa & Deniz
        TemaBilgi("Okyanus Derin", "Doğa & Deniz", 0xFF003049.toInt(), 0xFF005F73.toInt(), 0xFF0A4963.toInt(), 0xFFE0FBFC.toInt(), 0xFF0E6485.toInt(), 0xFF94D2BD.toInt()),
        TemaBilgi("Orman Yeşili", "Doğa & Deniz", 0xFF0F2A1B.toInt(), 0xFF1B4332.toInt(), 0xFF1F8A4C.toInt(), 0xFFFFFFFF.toInt(), 0xFF166B3A.toInt(), 0xFF74C69D.toInt()),
        TemaBilgi("Turkuaz Koy", "Doğa & Deniz", 0xFF004E64.toInt(), 0xFF00A5CF.toInt(), 0xFF006D87.toInt(), 0xFFFFFFFF.toInt(), 0xFF008AA8.toInt(), 0xFF9FFFCB.toInt()),
        TemaBilgi("Gün Batımı", "Doğa & Deniz", 0xFF540B0E.toInt(), 0xFFE09F3E.toInt(), 0xFF7A2622.toInt(), 0xFFFFF3B0.toInt(), 0xFF9E3B2B.toInt(), 0xFFFF7B00.toInt()),
        TemaBilgi("Sonbahar Yaprağı", "Doğa & Deniz", 0xFF3B1F0A.toInt(), 0xFF9A3412.toInt(), 0xFFE07B1A.toInt(), 0xFFFFFFFF.toInt(), 0xFFB85A00.toInt(), 0xFFFACC15.toInt()),
        TemaBilgi("Çöl Kumu", "Doğa & Deniz", 0xFF6B4423.toInt(), 0xFFC89D7C.toInt(), 0xFF8C5D36.toInt(), 0xFFFFF7ED.toInt(), 0xFFA67349.toInt(), 0xFFF59E0B.toInt()),
        TemaBilgi("Lavanta Tarlası", "Doğa & Deniz", 0xFF3C1E5E.toInt(), 0xFF7E57C2.toInt(), 0xFF543080.toInt(), 0xFFF3E5F5.toInt(), 0xFF6A3FA0.toInt(), 0xFFCE93D8.toInt()),
        TemaBilgi("Yağmur Bulutu", "Doğa & Deniz", 0xFF2B3A4A.toInt(), 0xFF526A82.toInt(), 0xFF3C4F63.toInt(), 0xFFEAF2F8.toInt(), 0xFF4F6780.toInt(), 0xFF7FB3D5.toInt()),
        TemaBilgi("Şelale", "Doğa & Deniz", 0xFF0A3642.toInt(), 0xFF1F7A8C.toInt(), 0xFF145261.toInt(), 0xFFE8F7FA.toInt(), 0xFF1C6C80.toInt(), 0xFF48CAE4.toInt()),
        TemaBilgi("Bambu Ormanı", "Doğa & Deniz", 0xFF1D3520.toInt(), 0xFF3A6B3E.toInt(), 0xFF2B4F2E.toInt(), 0xFFE8F5E9.toInt(), 0xFF3A6B3E.toInt(), 0xFF81C784.toInt()),

        // Uzay & Gece
        TemaBilgi("Samanyolu", "Uzay & Gece", 0xFF0B0921.toInt(), 0xFF2A1B4E.toInt(), 0xFF1D173D.toInt(), 0xFFE9E6FF.toInt(), 0xFF31265C.toInt(), 0xFF7C3AED.toInt()),
        TemaBilgi("Aurora Borealis", "Uzay & Gece", 0xFF041C2C.toInt(), 0xFF0E6B5E.toInt(), 0xFF0B3547.toInt(), 0xFFD4FFF5.toInt(), 0xFF124F5E.toInt(), 0xFF2DD4BF.toInt()),
        TemaBilgi("Nebula Mor", "Uzay & Gece", 0xFF1E1033.toInt(), 0xFF4C1D95.toInt(), 0xFF5B2EA6.toInt(), 0xFFFFFFFF.toInt(), 0xFF7A45CC.toInt(), 0xFFEC4899.toInt()),
        TemaBilgi("Ay Işığı", "Uzay & Gece", 0xFF111827.toInt(), 0xFF374151.toInt(), 0xFF1F2937.toInt(), 0xFFF3F4F6.toInt(), 0xFF4B5563.toInt(), 0xFF93C5FD.toInt()),
        TemaBilgi("Mars Yüzeyi", "Uzay & Gece", 0xFF2B0A0A.toInt(), 0xFF7F1D1D.toInt(), 0xFF521717.toInt(), 0xFFFEE2E2.toInt(), 0xFF752121.toInt(), 0xFFFB923C.toInt()),
        TemaBilgi("Kızıl Galaksi", "Uzay & Gece", 0xFF1A0614.toInt(), 0xFF5E0F3C.toInt(), 0xFF380C26.toInt(), 0xFFFCE7F3.toInt(), 0xFF521438.toInt(), 0xFFF472B6.toInt()),
        TemaBilgi("Yıldız Tozu", "Uzay & Gece", 0xFF090D16.toInt(), 0xFF1E293B.toInt(), 0xFF182234.toInt(), 0xFFFDE68A.toInt(), 0xFF26354F.toInt(), 0xFFFBBF24.toInt()),
        TemaBilgi("Derin Kozmos", "Uzay & Gece", 0xFF030712.toInt(), 0xFF111827.toInt(), 0xFF161F33.toInt(), 0xFFC7D2FE.toInt(), 0xFF23304C.toInt(), 0xFF818CF8.toInt()),

        // Spor
        TemaBilgi("Sarı Lacivert", "Spor", 0xFF001A4D.toInt(), 0xFF002B80.toInt(), 0xFF003399.toInt(), 0xFFFFEB3B.toInt(), 0xFF0040BF.toInt(), 0xFFFFD600.toInt()),
        TemaBilgi("Sarı Kırmızı", "Spor", 0xFF4D0000.toInt(), 0xFF800000.toInt(), 0xFFA30000.toInt(), 0xFFFFD54F.toInt(), 0xFFC40000.toInt(), 0xFFFFC107.toInt()),
        TemaBilgi("Siyah Beyaz", "Spor", 0xFF0A0A0A.toInt(), 0xFF242424.toInt(), 0xFF1C1C1C.toInt(), 0xFFFFFFFF.toInt(), 0xFF3A3A3A.toInt(), 0xFFE5E5E5.toInt()),
        TemaBilgi("Bordo Mavi", "Spor", 0xFF3B0617.toInt(), 0xFF005B8F.toInt(), 0xFF5C0D26.toInt(), 0xFFE0F7FA.toInt(), 0xFF0077B6.toInt(), 0xFF38BDF8.toInt()),
        TemaBilgi("Yeşil Beyaz", "Spor", 0xFF06402B.toInt(), 0xFF0B6E4F.toInt(), 0xFF0E805C.toInt(), 0xFFFFFFFF.toInt(), 0xFF12996E.toInt(), 0xFFFFFFFF.toInt()),
        TemaBilgi("Kırmızı Beyaz TR", "Spor", 0xFF8B0000.toInt(), 0xFFC92A2A.toInt(), 0xFFE03131.toInt(), 0xFFFFFFFF.toInt(), 0xFFA51D1D.toInt(), 0xFFFFFFFF.toInt()),
        TemaBilgi("Arjantin Mavi", "Spor", 0xFF004B87.toInt(), 0xFF74ACDF.toInt(), 0xFF1D6FA5.toInt(), 0xFFFFFFFF.toInt(), 0xFF3B8EC2.toInt(), 0xFFF6B40E.toInt()),
        TemaBilgi("Brezilya Altın", "Spor", 0xFF004D25.toInt(), 0xFF009B3A.toInt(), 0xFF006B2E.toInt(), 0xFFFFDF00.toInt(), 0xFF008539.toInt(), 0xFFFFDF00.toInt()),

        // Kış & Yılbaşı
        TemaBilgi("Karlı Masal", "Kış & Yılbaşı", 0xFF0B2545.toInt(), 0xFF1E6091.toInt(), 0xFF134074.toInt(), 0xFFF0F9FF.toInt(), 0xFF1E5799.toInt(), 0xFF7DD3FC.toInt()),
        TemaBilgi("Çam Işıltısı", "Kış & Yılbaşı", 0xFF072617.toInt(), 0xFF134E2E.toInt(), 0xFF0F3D25.toInt(), 0xFFFEF08A.toInt(), 0xFF1B5E3A.toInt(), 0xFFFACC15.toInt()),
        TemaBilgi("Yılbaşı Kırmızısı", "Kış & Yılbaşı", 0xFF450A0A.toInt(), 0xFF991B1B.toInt(), 0xFF7F1D1D.toInt(), 0xFFFFFBEB.toInt(), 0xFFB91C1C.toInt(), 0xFFFBBF24.toInt()),
        TemaBilgi("Buz Kristali", "Kış & Yılbaşı", 0xFF164E63.toInt(), 0xFF0891B2.toInt(), 0xFF0E7490.toInt(), 0xFFECFEFF.toInt(), 0xFF155E75.toInt(), 0xFF67E8F9.toInt()),
        TemaBilgi("Kış Gecesi", "Kış & Yılbaşı", 0xFF1E293B.toInt(), 0xFF334155.toInt(), 0xFF475569.toInt(), 0xFFF1F5F9.toInt(), 0xFF64748B.toInt(), 0xFF38BDF8.toInt()),
        TemaBilgi("Sıcak Şömine", "Kış & Yılbaşı", 0xFF2B1208.toInt(), 0xFF7C2D12.toInt(), 0xFF4D1E0E.toInt(), 0xFFFFEDD5.toInt(), 0xFF6B2A14.toInt(), 0xFFF97316.toInt()),

        // Pastel
        TemaBilgi("Pembe Şeker", "Pastel", 0xFFFCE7F3.toInt(), 0xFFFBCFE8.toInt(), 0xFFFFFFFF.toInt(), 0xFF831843.toInt(), 0xFFF9A8D4.toInt(), 0xFFDB2777.toInt()),
        TemaBilgi("Bebek Mavisi", "Pastel", 0xFFE0F2FE.toInt(), 0xFFBAE6FD.toInt(), 0xFFFFFFFF.toInt(), 0xFF0C4A6E.toInt(), 0xFF7DD3FC.toInt(), 0xFF0284C7.toInt()),
        TemaBilgi("Nane Yeşili", "Pastel", 0xFFD1FAE5.toInt(), 0xFFA7F3D0.toInt(), 0xFFFFFFFF.toInt(), 0xFF064E3B.toInt(), 0xFF6EE7B7.toInt(), 0xFF059669.toInt()),
        TemaBilgi("Şeftali", "Pastel", 0xFFFFEDD5.toInt(), 0xFFFED7AA.toInt(), 0xFFFFFFFF.toInt(), 0xFF7C2D12.toInt(), 0xFFFDBA74.toInt(), 0xFFEA580C.toInt()),
        TemaBilgi("Lila Rüya", "Pastel", 0xFFF3E8FF.toInt(), 0xFFE9D5FF.toInt(), 0xFFFFFFFF.toInt(), 0xFF4C1D95.toInt(), 0xFFD8B4FE.toInt(), 0xFF7C3AED.toInt()),
        TemaBilgi("Limon Sorbe", "Pastel", 0xFFFEF9C3.toInt(), 0xFFFEF08A.toInt(), 0xFFFFFFFF.toInt(), 0xFF713F12.toInt(), 0xFFFDE047.toInt(), 0xFFCA8A04.toInt()),
        TemaBilgi("Gül Kurusu", "Pastel", 0xFF3A0F27.toInt(), 0xFF6B214A.toInt(), 0xFFD6336C.toInt(), 0xFFFFFFFF.toInt(), 0xFFA61E4D.toInt(), 0xFFF9A8D4.toInt()),
        TemaBilgi("Kızıl Mercan", "Pastel", 0xFF7F1D1D.toInt(), 0xFFDC2626.toInt(), 0xFFEF4444.toInt(), 0xFFFFFFFF.toInt(), 0xFFB91C1C.toInt(), 0xFFFCA5A5.toInt())
    )

    val adlar: List<String> get() = liste.map { it.ad }
    val renk: List<IntArray> get() = liste.map { it.toIntArray() }
}
KLV_EOF
mkdir -p app/src/main/res/drawable
cat > app/src/main/res/drawable/ic_launcher_background.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="315"
        android:startColor="#0F172A"
        android:centerColor="#1E293B"
        android:endColor="#090D16"
        android:type="linear" />
</shape>
KLV_EOF
cat > app/src/main/res/drawable/ic_launcher_foreground.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <!-- Alt 3D tus derinlik golgesi -->
    <path
        android:fillColor="#FF060911"
        android:pathData="M31,26 L77,26 Q84,26 84,33 L84,78 Q84,85 77,85 L31,85 Q24,85 24,78 L24,33 Q24,26 31,26 Z" />
    <!-- 3D tus yan govdesi (Altin/Kehribar kenar) -->
    <path
        android:fillColor="#FFB45309"
        android:pathData="M31,24 L77,24 Q83,24 83,30 L83,75 Q83,81 77,81 L31,81 Q25,81 25,75 L25,30 Q25,24 31,24 Z" />
    <!-- Tus ust yuzeyi -->
    <path
        android:fillColor="#FF1E293B"
        android:pathData="M31,24 L77,24 Q83,24 83,30 L83,71 Q83,77 77,77 L31,77 Q25,77 25,71 L25,30 Q25,24 31,24 Z" />
    <!-- Tus ust kenar parlak altın cercevesi -->
    <path
        android:fillColor="#00000000"
        android:strokeColor="#FFF59E0B"
        android:strokeWidth="1.6"
        android:pathData="M31,24.8 L77,24.8 Q82.2,24.8 82.2,30 L82.2,71 Q82.2,76.2 77,76.2 L31,76.2 Q25.8,76.2 25.8,71 L25.8,30 Q25.8,24.8 31,24.8 Z" />
    <!-- Kalin K harfi golgesi -->
    <path
        android:fillColor="#AA000000"
        android:pathData="M39,35.5 L47.5,35.5 L47.5,48.5 L60.5,35.5 L71,35.5 L56,50 L72,66.5 L61,66.5 L47.5,52.5 L47.5,66.5 L39,66.5 Z" />
    <!-- Kalin Parlak Altin K Harfi -->
    <path
        android:fillColor="#FFFBBF24"
        android:pathData="M39,34 L47.5,34 L47.5,47 L60.5,34 L71,34 L56,48.5 L72,65 L61,65 L47.5,51 L47.5,65 L39,65 Z" />
    <!-- Alt mini klavye tus seridi -->
    <path
        android:fillColor="#FF38BDF8"
        android:pathData="M33,70.5 L43,70.5 Q44.5,70.5 44.5,72 Q44.5,73.5 43,73.5 L33,73.5 Q31.5,73.5 31.5,72 Q31.5,70.5 33,70.5 Z" />
    <path
        android:fillColor="#FFF59E0B"
        android:pathData="M48,70.5 L60,70.5 Q61.5,70.5 61.5,72 Q61.5,73.5 60,73.5 L48,73.5 Q46.5,73.5 46.5,72 Q46.5,70.5 48,70.5 Z" />
    <path
        android:fillColor="#FF38BDF8"
        android:pathData="M65,70.5 L75,70.5 Q76.5,70.5 76.5,72 Q76.5,73.5 75,73.5 L65,73.5 Q63.5,73.5 63.5,72 Q63.5,70.5 65,70.5 Z" />
</vector>
KLV_EOF
mkdir -p app/src/main/res/mipmap-anydpi-v26
cat > app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
KLV_EOF
cat > app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
KLV_EOF
python3 - <<'PY_EOF'
import os, zlib, struct

def make_png(path, size=192):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    w = h = size
    rows = []
    for y in range(h):
        row = bytearray([0])
        for x in range(w):
            nx, ny = x / w, y / h
            # Koyu lacivert arka plan
            r, g, b, a = 15, 23, 42, 255
            # 3D tus govdesi (0.18 - 0.82)
            if 0.18 <= nx <= 0.82 and 0.18 <= ny <= 0.84:
                if ny > 0.78:
                    r, g, b = 180, 83, 9   # altin 3D alt kenar
                elif nx <= 0.20 or nx >= 0.80 or ny <= 0.20:
                    r, g, b = 245, 158, 11 # altin cerceve
                else:
                    r, g, b = 30, 41, 59   # tus ust yuzey
            # Altin K harfi
            in_stem = (0.34 <= nx <= 0.43) and (0.30 <= ny <= 0.68)
            diag_up = (0.42 <= nx <= 0.67) and abs((ny - 0.49) + (nx - 0.42) * 0.76) <= 0.055 and ny <= 0.51
            diag_dn = (0.42 <= nx <= 0.68) and abs((ny - 0.49) - (nx - 0.42) * 0.76) <= 0.055 and ny >= 0.48
            if in_stem or diag_up or diag_dn:
                r, g, b = 251, 191, 36
            # Alt 3 mini tus cizgisi
            if 0.72 <= ny <= 0.755:
                if 0.27 <= nx <= 0.40 or 0.60 <= nx <= 0.73:
                    r, g, b = 56, 189, 248
                elif 0.43 <= nx <= 0.57:
                    r, g, b = 245, 158, 11
            row.extend((r, g, b, a))
        rows.append(bytes(row))
    raw = b"".join(rows)
    def chunk(tag, data):
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xffffffff)
    ihdr = struct.pack("!IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = bytes([137, 80, 78, 71, 13, 10, 26, 10]) + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

for d, sz in [("mipmap-mdpi", 48), ("mipmap-hdpi", 72), ("mipmap-xhdpi", 96), ("mipmap-xxhdpi", 144), ("mipmap-xxxhdpi", 192)]:
    make_png(f"app/src/main/res/{d}/ic_launcher.png", sz)
    make_png(f"app/src/main/res/{d}/ic_launcher_round.png", sz)
PY_EOF
mkdir -p app/src/main/res/xml
cat > app/src/main/res/xml/method.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<input-method xmlns:android="http://schemas.android.com/apk/res/android"
    android:settingsActivity="com.umit.kalinklavye.MainActivity" />
KLV_EOF
cat > app/src/main/res/xml/accessibility_service.xml <<'KLV_EOF'
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityEventTypes="typeAllMask"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault|flagRetrieveInteractiveWindows"
    android:canPerformGestures="true"
    android:canRetrieveWindowContent="true"
    android:notificationTimeout="100" />
KLV_EOF
cat > build.gradle.kts <<'KLV_EOF'
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
KLV_EOF
cat > gradle.properties <<'KLV_EOF'
org.gradle.jvmargs=-Xmx2g
kotlin.code.style=official
KLV_EOF
cat > settings.gradle.kts <<'KLV_EOF'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = "KalinKlavye"
include(":app")
KLV_EOF
