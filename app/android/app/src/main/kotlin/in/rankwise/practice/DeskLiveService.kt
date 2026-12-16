package `in`.rankwise.practice

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * The live desk card (Kira chose instant green): while a desk card is on the home screen, this keeps a small engine
 * running `deskWidgetLive` (lib/main.dart) with the mailbox stream open, so the full stop turns green as soon as a
 * line arrives, with the app closed. Android requires a notice for that and won't let an app hide it; it is silent,
 * minimised (no status-bar icon), in its own "Exam countdown" channel, and always reads "Countdown widget is on",
 * never about being connected and never like a ping (Kira, 16 Dec). Android 13+ lets the person
 * switch that channel off, or swipe the notice away on 14+, and the live card keeps running.
 */
class DeskLiveService : Service() {
    private var engine: FlutterEngine? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!DeskWidgets.hasWidgets(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        notice()
        if (engine == null) startEngine()
        return START_STICKY
    }

    private fun notice() {
        val n = build(this)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_REMOTE_MESSAGING)
        } else {
            startForeground(ID, n)
        }
        running = true
    }

    private fun startEngine() {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
            val e = FlutterEngine(applicationContext)
            engine = e
            MethodChannel(e.dartExecutor.binaryMessenger, "in.rankwise/desk").setMethodCallHandler { call, result ->
                when (call.method) {
                    "show" -> {
                        (call.arguments as? Map<*, *>)?.let { DeskWidgets.save(applicationContext, it) }
                        result.success(null)
                    }
                    else -> result.success(null)
                }
            }
            e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "deskWidgetLive"))
        } catch (t: Throwable) {
            engine = null
        }
    }

    override fun onDestroy() {
        running = false
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    companion object {
        const val CHANNEL = "desk_countdown"

        /**
         * Always the same plain line (Kira, 16 Dec): when it read like the countdown it was mistaken for a ping. A
         * real ping is a study reminder that names the cue term and chimes; this one never changes and never sounds.
         */
        const val TEXT = "Countdown widget is on"
        private const val ID = 4207

        /** Starts the live card if a desk card is on the home screen. Android may refuse from the background. */
        fun start(ctx: Context) {
            if (!DeskWidgets.hasWidgets(ctx)) return
            try {
                ctx.startForegroundService(Intent(ctx, DeskLiveService::class.java))
            } catch (t: Throwable) {
                // Not allowed right now (background start limits): the 15-minute check covers until the app opens.
            }
        }

        @Volatile private var running = false

        fun ensureChannel(ctx: Context) {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            nm.deleteNotificationChannel("desk_live") // the old "Staying connected" channel
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Exam countdown", NotificationManager.IMPORTANCE_MIN).apply {
                setShowBadge(false)
                setSound(null, null)
                enableVibration(false)
            })
        }

        private fun build(ctx: Context): Notification {
            ensureChannel(ctx)
            val open = PendingIntent.getActivity(ctx, 2, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            return Notification.Builder(ctx, CHANNEL)
                .setSmallIcon(ctx.applicationInfo.icon)
                .setContentText(TEXT)
                .setOngoing(true)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
                .setContentIntent(open)
                .build()
        }

        /** The card changed: the notice follows its countdown. */
        fun refresh(ctx: Context) {
            if (!running) return
            try {
                ctx.getSystemService(NotificationManager::class.java).notify(ID, build(ctx))
            } catch (t: Throwable) {}
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, DeskLiveService::class.java))
        }
    }
}

/** After a restart or an update, the live card starts again by itself. */
class DeskLiveBoot : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            DeskLiveService.start(context)
            DeskWidgets.schedule(context)
        }
    }
}
