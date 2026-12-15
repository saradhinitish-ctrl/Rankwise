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
 * line arrives, with the app closed. Android requires a notice for that; it is silent, minimised (no status-bar
 * icon) and says only "Rankwise is staying connected".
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
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Staying connected", NotificationManager.IMPORTANCE_MIN).apply {
            setShowBadge(false)
            setSound(null, null)
            enableVibration(false)
        })
        val open = PendingIntent.getActivity(this, 2, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val n = Notification.Builder(this, CHANNEL)
            .setSmallIcon(applicationInfo.icon)
            .setContentText("Rankwise is staying connected")
            .setOngoing(true)
            .setShowWhen(false)
            .setContentIntent(open)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_REMOTE_MESSAGING)
        } else {
            startForeground(ID, n)
        }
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
        engine?.destroy()
        engine = null
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "desk_live"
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
