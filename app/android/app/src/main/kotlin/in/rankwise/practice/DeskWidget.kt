package `in`.rankwise.practice

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.widget.RemoteViews
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * The desk card on the home screen (Kira, 15 Dec): the same JEE countdown as on the Mac, drawn by the app as a
 * picture (lib/practice/desk_paint.dart) for day and night; the launcher's own theme picks which one shows. It
 * never holds anything but the two pictures. Tapping it opens Rankwise.
 */
class DeskWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        DeskWidgets.render(context)
        DeskWidgets.schedule(context, now = true)
        DeskLiveService.start(context)
    }

    override fun onEnabled(context: Context) {
        DeskWidgets.schedule(context, now = true)
        DeskLiveService.start(context)
    }

    override fun onDisabled(context: Context) {
        try {
            WorkManager.getInstance(context).cancelUniqueWork(DeskWidgets.PERIODIC)
        } catch (t: Throwable) {}
        DeskLiveService.stop(context)
    }
}

object DeskWidgets {
    const val PERIODIC = "desk-card-check"

    fun hasWidgets(ctx: Context): Boolean =
        AppWidgetManager.getInstance(ctx).getAppWidgetIds(ComponentName(ctx, DeskWidget::class.java)).isNotEmpty()

    private fun dir(ctx: Context) = File(ctx.filesDir, "desk_widget").apply { mkdirs() }

    /** From Dart: {on, day: png, night: png}. */
    fun save(ctx: Context, args: Map<*, *>) {
        val d = dir(ctx)
        if (args["on"] == false) {
            File(d, "day.png").delete()
            File(d, "night.png").delete()
        } else {
            (args["day"] as? ByteArray)?.let { File(d, "day.png").writeBytes(it) }
            (args["night"] as? ByteArray)?.let { File(d, "night.png").writeBytes(it) }
        }
        render(ctx)
    }

    fun render(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val ids = mgr.getAppWidgetIds(ComponentName(ctx, DeskWidget::class.java))
        if (ids.isEmpty()) return
        val views = RemoteViews(ctx.packageName, R.layout.desk_widget)
        val d = dir(ctx)
        for ((id, name) in listOf(R.id.desk_day to "day.png", R.id.desk_night to "night.png")) {
            val bmp = File(d, name).takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) }
            if (bmp != null) views.setImageViewBitmap(id, bmp) else views.setImageViewResource(id, R.drawable.desk_widget_preview)
        }
        val open = Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        views.setOnClickPendingIntent(R.id.desk_root,
            PendingIntent.getActivity(ctx, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        mgr.updateAppWidget(ids, views)
    }

    /** Every 15 minutes (Android's shortest), with a network, while a card is on the home screen. */
    fun schedule(ctx: Context, now: Boolean = false) {
        try {
            scheduleOrThrow(ctx, now)
        } catch (t: Throwable) {
            // The live card and the open app still keep it fresh; never let the backup check take the app down.
        }
    }

    private fun scheduleOrThrow(ctx: Context, now: Boolean) {
        if (!hasWidgets(ctx)) return
        val wm = WorkManager.getInstance(ctx)
        val net = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
        wm.enqueueUniquePeriodicWork(PERIODIC, ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<DeskCheckWorker>(15, TimeUnit.MINUTES).setConstraints(net).build())
        if (now) {
            wm.enqueueUniqueWork("desk-card-now", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<DeskCheckWorker>().setConstraints(net).build())
        }
    }
}

/**
 * The background check: while Rankwise itself isn't running, start its Dart code headless at `deskWidgetCheck`
 * (lib/main.dart), which looks at this phone's mailbox the way the locked watch does and sends a fresh picture.
 */
class DeskCheckWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        val ctx = applicationContext
        if (!DeskWidgets.hasWidgets(ctx) || MainActivity.engineAlive) return Result.success()
        val finished = CountDownLatch(1)
        val main = Handler(Looper.getMainLooper())
        var engine: FlutterEngine? = null
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(ctx)
                loader.ensureInitializationComplete(ctx, null)
                val e = FlutterEngine(ctx)
                engine = e
                MethodChannel(e.dartExecutor.binaryMessenger, "in.rankwise/desk").setMethodCallHandler { call, result ->
                    when (call.method) {
                        "show" -> {
                            (call.arguments as? Map<*, *>)?.let { DeskWidgets.save(ctx, it) }
                            result.success(null)
                        }
                        "done" -> {
                            result.success(null)
                            finished.countDown()
                        }
                        else -> result.notImplemented()
                    }
                }
                e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "deskWidgetCheck"))
            } catch (t: Throwable) {
                finished.countDown()
            }
        }
        finished.await(50, TimeUnit.SECONDS)
        main.post { engine?.destroy() }
        return Result.success()
    }
}
