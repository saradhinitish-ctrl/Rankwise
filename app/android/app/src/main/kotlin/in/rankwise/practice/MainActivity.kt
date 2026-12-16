package `in`.rankwise.practice

import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.IntentFilter
import android.media.AudioManager
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        /** While the app's own engine runs, it keeps the desk card fresh and the background check stands aside. */
        @Volatile var engineAlive = false
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        engineAlive = false
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engineAlive = true
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "in.rankwise/desk").setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    try {
                        (call.arguments as? Map<*, *>)?.let { DeskWidgets.save(applicationContext, it) }
                        DeskWidgets.schedule(applicationContext)
                        DeskLiveService.start(applicationContext) // from the open app, Android allows it
                    } catch (t: Throwable) {
                        // The home-screen card is extra; it must never close the app.
                    }
                    result.success(null)
                }
                "noticeSettings" -> {
                    // The widget's own notice category, so it can be switched off without touching the pings.
                    try {
                        DeskLiveService.ensureChannel(applicationContext)
                        startActivity(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            .putExtra(Settings.EXTRA_CHANNEL_ID, DeskLiveService.CHANNEL))
                    } catch (t: Throwable) {}
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        Voice(this).register(flutterEngine)
        Updates(this).register(flutterEngine)
        Shield(this).register(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "in.rankwise/system").setMethodCallHandler { call, result ->
            when (call.method) {
                // 17.3: an app can't uninstall itself; it opens the system dialog and the person taps Uninstall.
                "remove" -> {
                    try {
                        val i = Intent(Intent.ACTION_DELETE, Uri.parse("package:$packageName"))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(false)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                // 24.5: the copied summary is marked sensitive so the clipboard preview does not show it.
                "copyConcealed" -> {
                    val text = call.argument<String>("text") ?: ""
                    val clip = ClipData.newPlainText("summary", text)
                    if (Build.VERSION.SDK_INT >= 33) {
                        clip.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
                    } else {
                        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
                    }
                    (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
                    result.success(true)
                }
                // 15: the call's foreground service (microphone, plus screen capture while sharing).
                // Study music links open in the browser or music app; only web links are opened.
                "openLink" -> {
                    try {
                        val u = Uri.parse(call.argument<String>("url") ?: "")
                        if (u.scheme == "https" || u.scheme == "http") {
                            val i = Intent(Intent.ACTION_VIEW, u)
                            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(i)
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "callService" -> {
                    CallService.set(this, call.argument<Boolean>("on") ?: false, call.argument<Boolean>("screen") ?: false)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        CallService.set(this, false, false)
        Shield.current?.off()
        super.onDestroy()
    }
}

/**
 * 11.16: voice notes play from bytes in memory (leak row 8) through MediaPlayer, with no media session and no media
 * notification, so nothing shows on the lock screen or on headphones (leak row 24). Unplugging headphones pauses.
 */
class Voice(private val ctx: Context) : EventChannel.StreamHandler {
    private var player: MediaPlayer? = null
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            val p = player ?: return
            if (p.isPlaying) sink?.success(mapOf("e" to "pos", "ms" to p.currentPosition))
            main.postDelayed(this, 100)
        }
    }
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, i: Intent?) {
            val p = player ?: return
            if (p.isPlaying) {
                p.pause()
                sink?.success(mapOf("e" to "noisy"))
            }
        }
    }
    private var listening = false

    private class Bytes(private val data: ByteArray) : MediaDataSource() {
        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (position >= data.size) return -1
            val n = minOf(size, data.size - position.toInt())
            System.arraycopy(data, position.toInt(), buffer, offset, n)
            return n
        }
        override fun getSize(): Long = data.size.toLong()
        override fun close() {}
    }

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "in.rankwise/voice").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    stop()
                    val p = MediaPlayer()
                    p.setDataSource(Bytes(call.argument<ByteArray>("data")!!))
                    p.prepare()
                    p.playbackParams = p.playbackParams.setSpeed((call.argument<Double>("speed") ?: 1.0).toFloat())
                    p.seekTo(call.argument<Int>("from") ?: 0)
                    p.setOnCompletionListener { sink?.success(mapOf("e" to "done")) }
                    p.start()
                    player = p
                    if (!listening) {
                        ctx.registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY), Context.RECEIVER_NOT_EXPORTED)
                        listening = true
                    }
                    main.post(tick)
                    result.success(true)
                }
                "pause" -> { player?.pause(); result.success(null) }
                "resume" -> { player?.start(); result.success(null) }
                "seek" -> { player?.seekTo(call.argument<Int>("ms") ?: 0); result.success(null) }
                "speed" -> {
                    player?.let { it.playbackParams = it.playbackParams.setSpeed((call.argument<Double>("speed") ?: 1.0).toFloat()) }
                    result.success(null)
                }
                "stop" -> { stop(); result.success(null) }
                else -> result.notImplemented()
            }
        }
        EventChannel(engine.dartExecutor.binaryMessenger, "in.rankwise/voice/events").setStreamHandler(this)
    }

    private fun stop() {
        main.removeCallbacks(tick)
        player?.release()
        player = null
        if (listening) {
            ctx.unregisterReceiver(noisy)
            listening = false
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
    override fun onCancel(arguments: Any?) { sink = null }
}

/**
 * 19.4: installs a verified update through a PackageInstaller session. Dart has already checked SHA-256 and the
 * Ed25519 signature; Android checks that the APK carries the same signing key as the installed app. The person
 * confirms once in the system sheet ("Update"). The file is deleted afterwards either way.
 */
class Updates(private val ctx: Context) {
    companion object {
        const val ACTION = "in.rankwise.practice.UPDATE_STATUS"
        var pending: MethodChannel.Result? = null
    }

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "in.rankwise/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> install(call.argument<String>("path")!!, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun install(path: String, result: MethodChannel.Result) {
        val file = java.io.File(path)
        // Only files in this app's own storage, never a path handed in from elsewhere.
        if (!file.canonicalPath.startsWith(ctx.filesDir.parentFile!!.canonicalPath) || !file.exists()) {
            result.success(false); return
        }
        try {
            val installer = ctx.packageManager.packageInstaller
            val params = android.content.pm.PackageInstaller.SessionParams(android.content.pm.PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            params.setAppPackageName(ctx.packageName)
            if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(android.content.pm.PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            val id = installer.createSession(params)
            installer.openSession(id).use { session ->
                session.openWrite("rankwise.apk", 0, file.length()).use { out ->
                    file.inputStream().use { it.copyTo(out) }
                    session.fsync(out)
                }
                pending = result
                val intent = Intent(ctx, UpdateStatus::class.java).setAction(ACTION)
                val flags = android.app.PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) android.app.PendingIntent.FLAG_MUTABLE else 0)
                val sender = android.app.PendingIntent.getBroadcast(ctx, id, intent, flags)
                session.commit(sender.intentSender)
            }
        } catch (e: Exception) {
            file.delete()
            result.success(false)
        }
    }
}

class UpdateStatus : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(android.content.pm.PackageInstaller.EXTRA_STATUS, -999)) {
            android.content.pm.PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                confirm?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (confirm != null) context.startActivity(confirm)
            }
            android.content.pm.PackageInstaller.STATUS_SUCCESS -> { Updates.pending?.success(true); Updates.pending = null }
            else -> { Updates.pending?.success(false); Updates.pending = null }
        }
    }
}

/**
 * Screenshot shield (round 2): FLAG_SECURE while the private area is open, so screenshots and recordings come out
 * black and the app switcher card is blank. On Android 14+ a screenshot attempt is reported, and on Android 15+ a
 * recording that can see the window; Dart tells the other side. Practice is never shielded.
 */
class Shield(private val activity: android.app.Activity) : EventChannel.StreamHandler {
    companion object { var current: Shield? = null }
    private var sink: EventChannel.EventSink? = null
    private var on = false
    private var shotCb: Any? = null
    private var recCb: Any? = null

    fun register(engine: FlutterEngine) {
        current = this
        MethodChannel(engine.dartExecutor.binaryMessenger, "in.rankwise/shield").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                if (call.argument<Boolean>("on") == true) on() else off()
                result.success(true)
            } else result.notImplemented()
        }
        EventChannel(engine.dartExecutor.binaryMessenger, "in.rankwise/shield/events").setStreamHandler(this)
    }

    private fun on() {
        if (on) return
        on = true
        activity.window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                val cb = android.app.Activity.ScreenCaptureCallback { sink?.success("shot") }
                activity.registerScreenCaptureCallback(activity.mainExecutor, cb)
                shotCb = cb
            }
            if (Build.VERSION.SDK_INT >= 35) {
                val wm = activity.getSystemService(android.view.WindowManager::class.java)
                val cb = java.util.function.Consumer<Int> { state ->
                    if (state == android.view.WindowManager.SCREEN_RECORDING_STATE_VISIBLE) main.post { sink?.success("rec") }
                }
                val initial = wm.addScreenRecordingCallback(activity.mainExecutor, cb)
                recCb = cb
                if (initial == android.view.WindowManager.SCREEN_RECORDING_STATE_VISIBLE) sink?.success("rec")
            }
        } catch (e: Exception) {
            // Permission missing or an OEM quirk: the flag alone still blocks the capture.
        }
    }

    private val main = Handler(Looper.getMainLooper())

    fun off() {
        if (!on) return
        on = false
        activity.window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        try {
            if (Build.VERSION.SDK_INT >= 34) (shotCb as? android.app.Activity.ScreenCaptureCallback)?.let { activity.unregisterScreenCaptureCallback(it) }
            if (Build.VERSION.SDK_INT >= 35) {
                @Suppress("UNCHECKED_CAST")
                (recCb as? java.util.function.Consumer<Int>)?.let { activity.getSystemService(android.view.WindowManager::class.java).removeScreenRecordingCallback(it) }
            }
        } catch (e: Exception) {}
        shotCb = null
        recCb = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { sink = events }
    override fun onCancel(arguments: Any?) { sink = null }
}
