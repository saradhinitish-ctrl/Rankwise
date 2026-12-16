package `in`.rankwise.practice

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.os.Handler
import android.os.Looper
import android.view.View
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

    /** Taps on the card's own parts: the countdown and the bottom line change in place, without opening anything. */
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            DeskWidgets.TAP_COUNT -> DeskWidgets.step(context, DeskWidgets.UP)
            DeskWidgets.TAP_INFO -> DeskWidgets.step(context, DeskWidgets.LOW)
            else -> super.onReceive(context, intent)
        }
    }
}

object DeskWidgets {
    const val PERIODIC = "desk-card-check"
    const val TAP_COUNT = "in.rankwise.practice.DESK_COUNT"
    const val TAP_INFO = "in.rankwise.practice.DESK_INFO"
    const val UP = "up"
    const val LOW = "low"
    private val themes = listOf("day", "night")

    fun hasWidgets(ctx: Context): Boolean =
        AppWidgetManager.getInstance(ctx).getAppWidgetIds(ComponentName(ctx, DeskWidget::class.java)).isNotEmpty()

    private fun dir(ctx: Context) = File(ctx.filesDir, "desk_widget").apply { mkdirs() }
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("desk_widget", Context.MODE_PRIVATE)

    /** How many pictures a part has, and which one shows (what the last taps chose). */
    private fun count(ctx: Context, part: String) = prefs(ctx).getInt("${part}_n", 0)
    private fun shown(ctx: Context, part: String): Int {
        val n = count(ctx, part)
        return if (n <= 0) 0 else prefs(ctx).getInt("${part}_i", 0) % n
    }

    /** The line for the quiet notice that keeps the live card running (it reads like the countdown). */
    fun line(ctx: Context): String = prefs(ctx).getString("line", null) ?: "JEE Main · exam countdown"

    /** From Dart: {on, up_day/up_night/low_day/low_night: [png…], line}. */
    fun save(ctx: Context, args: Map<*, *>) {
        val d = dir(ctx)
        val before = line(ctx)
        val p = prefs(ctx).edit()
        if (args["on"] == false) {
            d.listFiles()?.forEach { it.delete() }
            p.putInt("${UP}_n", 0).putInt("${LOW}_n", 0)
        } else {
            for (part in listOf(UP, LOW)) {
                var n = 0
                for (t in themes) {
                    val list = (args["${part}_$t"] as? List<*>)?.mapNotNull { it as? ByteArray } ?: continue
                    list.take(3).forEachIndexed { i, png -> File(d, "$part${i}_$t.png").writeBytes(png) }
                    n = list.size.coerceAtMost(3)
                }
                if (n > 0) p.putInt("${part}_n", n)
            }
            (args["line"] as? String)?.let { p.putString("line", it) }
            File(d, "day.png").delete() // the whole-card pictures of builds before the card answered taps
            File(d, "night.png").delete()
        }
        p.apply()
        render(ctx)
        // The notice follows the countdown (once a day or so), never the turn mark, and a swiped-away notice stays away.
        if (line(ctx) != before) DeskLiveService.refresh(ctx)
    }

    /**
     * The whole card for a theme: the chosen countdown slice above the chosen bottom-line slice, joined here into one
     * picture. One picture scales as one card at any widget size (build 63 showed the two slices as separate pictures,
     * and a launcher scaled them differently, so the card looked split).
     */
    private fun card(ctx: Context, t: String): Bitmap? {
        val d = dir(ctx)
        val up = File(d, "$UP${shown(ctx, UP)}_$t.png").takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) } ?: return null
        val low = File(d, "$LOW${shown(ctx, LOW)}_$t.png").takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) } ?: return null
        if (up.width != low.width) return null
        val out = Bitmap.createBitmap(up.width, up.height + low.height, Bitmap.Config.ARGB_8888)
        Canvas(out).apply {
            drawBitmap(up, 0f, 0f, null)
            drawBitmap(low, 0f, up.height.toFloat(), null)
        }
        up.recycle()
        low.recycle()
        return out
    }

    private fun slot(ctx: Context) = prefs(ctx).getInt("slot", 0) and 1
    private val flippers = mapOf("day" to R.id.flip_day, "night" to R.id.flip_night)
    private val slots = mapOf("day" to listOf(R.id.card0_day, R.id.card1_day), "night" to listOf(R.id.card0_night, R.id.card1_night))

    /** A tap on the countdown or the bottom line: the next card goes into the hidden picture and fades in. */
    fun step(ctx: Context, part: String) {
        try {
            val n = count(ctx, part)
            if (n <= 1) return
            val next = (shown(ctx, part) + 1) % n
            val to = 1 - slot(ctx)
            prefs(ctx).edit().putInt("${part}_i", next).putInt("slot", to).apply()
            val mgr = AppWidgetManager.getInstance(ctx)
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, DeskWidget::class.java))
            if (ids.isEmpty()) return
            val views = RemoteViews(ctx.packageName, R.layout.desk_widget)
            for (t in themes) {
                val bmp = card(ctx, t) ?: continue
                views.setImageViewBitmap(slots.getValue(t)[to], bmp)
                views.setDisplayedChild(flippers.getValue(t), to)
            }
            mgr.partiallyUpdateAppWidget(ids, views)
        } catch (t: Throwable) {
            render(ctx)
        }
    }

    fun render(ctx: Context) {
        try {
            val mgr = AppWidgetManager.getInstance(ctx)
            val ids = mgr.getAppWidgetIds(ComponentName(ctx, DeskWidget::class.java))
            if (ids.isEmpty()) return
            try {
                mgr.updateAppWidget(ids, views(ctx, themes))
            } catch (t: IllegalArgumentException) {
                // Too many pixels for this launcher: send only the theme the phone shows now.
                val night = (ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
                mgr.updateAppWidget(ids, views(ctx, listOf(if (night) "night" else "day")))
            }
        } catch (t: Throwable) {
            // The card keeps its last picture.
        }
    }

    private fun views(ctx: Context, which: List<String>): RemoteViews {
        val views = RemoteViews(ctx.packageName, R.layout.desk_widget)
        val at = slot(ctx)
        var drawn = which.isNotEmpty()
        for (t in which) {
            val bmp = card(ctx, t)
            if (bmp == null) {
                drawn = false
                continue
            }
            views.setImageViewBitmap(slots.getValue(t)[at], bmp)
            views.setDisplayedChild(flippers.getValue(t), at)
        }
        views.setViewVisibility(R.id.desk_card, if (drawn) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.desk_preview, if (drawn) View.GONE else View.VISIBLE)

        // Only the label opens Rankwise; the countdown and the bottom line answer in place.
        val open = Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val openPi = PendingIntent.getActivity(ctx, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        fun tap(action: String, code: Int) = PendingIntent.getBroadcast(ctx, code,
            Intent(ctx, DeskWidget::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        views.setOnClickPendingIntent(R.id.desk_preview, openPi)
        for (id in listOf(R.id.open_day, R.id.open_night)) views.setOnClickPendingIntent(id, openPi)
        for (id in listOf(R.id.count_day, R.id.count_night)) views.setOnClickPendingIntent(id, tap(TAP_COUNT, 11))
        for (id in listOf(R.id.info_day, R.id.info_night)) views.setOnClickPendingIntent(id, tap(TAP_INFO, 12))
        return views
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
