package `in`.rankwise.practice

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
                else -> result.notImplemented()
            }
        }
    }
}
