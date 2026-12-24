package pk.dealsapp.pk_deals

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    /** The app's side of lib/updater.dart. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val app = applicationContext
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salemela/updater")
        channel.setMethodCallHandler { call, result ->
            if (!Updater.enabled(app)) return@setMethodCallHandler result.success(null)
            // runs off the main thread, answers on it
            fun work(f: () -> Any?) {
                thread {
                    val r = runCatching(f)
                    runOnUiThread {
                        r.fold({ result.success(it) }, { result.error("update", it.message, null) })
                    }
                }
            }
            when (call.method) {
                "check" -> work {
                    Updater.schedule(app)
                    Updater.newer(app)?.let {
                        mapOf(
                            "version" to it.version,
                            "size" to it.size,
                            "ready" to Updater.ready(app, it),
                            // will arrive on its own, no need to ask
                            "auto" to (Updater.silent(app) && !Updater.metered(app)),
                        )
                    }
                }
                "install" -> work {
                    Updater.newer(app)?.let { info ->
                        Updater.download(app, info) { pct ->
                            runOnUiThread { channel.invokeMethod("progress", pct) }
                        }
                        Updater.install(app, info, ask = true)
                    }
                    null
                }
                else -> result.notImplemented()
            }
        }
    }
}
