package pk.dealsapp.pk_deals

import android.app.ActivityManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.os.Build
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

/**
 * Keeps the APK version of the app up to date (Google Play does it for the
 * Play version, which is built without the "selfupdate" manifest, so
 * everything here is off there).
 *
 * update.json in the newest GitHub release says which version is out. Android
 * lets an app update itself without asking only from Android 12, and only
 * once the app was itself the one that installed the current version. So the
 * first update asks for a tap; the next ones install on their own, over
 * Wi-Fi, while the app isn't being used.
 */
object Updater {
    class Info(val code: Long, val version: String, val url: String, val sha256: String, val size: Long)

    private const val URL_KEY = "pk.salemela.update_url"

    private fun prefs(c: Context) = c.getSharedPreferences("updater", Context.MODE_PRIVATE)

    private fun feed(c: Context): String? = c.packageManager
        .getApplicationInfo(c.packageName, PackageManager.GET_META_DATA)
        .metaData?.getString(URL_KEY)?.takeIf { it.isNotEmpty() }

    fun enabled(c: Context) = feed(c) != null

    private fun currentCode(c: Context): Long {
        val p = c.packageManager.getPackageInfo(c.packageName, 0)
        @Suppress("DEPRECATION")
        return if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else p.versionCode.toLong()
    }

    /** The newer version that is out, or null. Throws without a network. */
    fun newer(c: Context): Info? {
        val con = open(feed(c) ?: return null)
        val j = try {
            if (con.responseCode != 200) throw IOException("HTTP ${con.responseCode}")
            JSONObject(con.inputStream.bufferedReader().readText())
        } finally {
            con.disconnect()
        }
        val info = Info(
            j.getLong("code"), j.getString("version"), j.getString("url"),
            j.getString("sha256").lowercase(), j.getLong("size"),
        )
        // downloads that are no longer needed
        dir(c).listFiles()?.forEach { if (!it.name.startsWith("${info.code}.")) it.delete() }
        if (info.code <= currentCode(c)) {
            dir(c).listFiles()?.forEach { it.delete() }
            return null
        }
        return info
    }

    private fun open(url: String) = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = 15000
        readTimeout = 30000
        useCaches = false
    }

    private fun dir(c: Context) = File(c.filesDir, "update").apply { mkdirs() }
    private fun apk(c: Context, i: Info) = File(dir(c), "${i.code}.apk")
    fun ready(c: Context, i: Info) = apk(c, i).exists()

    /** Downloads the APK (going on where a broken download stopped) and
     *  checks it arrived whole. One download at a time. */
    @Synchronized
    fun download(c: Context, i: Info, stopped: () -> Boolean = { false }, progress: (Int) -> Unit = {}) {
        if (ready(c, i)) return
        val part = File(dir(c), "${i.code}.part")
        if (part.length() > i.size) part.delete()
        if (part.length() < i.size) {
            val con = open(i.url)
            if (part.length() > 0) con.setRequestProperty("Range", "bytes=${part.length()}-")
            try {
                val code = con.responseCode
                if (code != 200 && code != 206) throw IOException("HTTP $code")
                var done = if (code == 206) part.length() else 0L
                var last = -1
                java.io.FileOutputStream(part, code == 206).use { out ->
                    con.inputStream.use { input ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            if (stopped()) throw IOException("stopped")
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            done += n
                            val pct = (done * 100 / i.size).toInt().coerceIn(0, 100)
                            if (pct != last) { last = pct; progress(pct) }
                        }
                    }
                }
            } finally {
                con.disconnect()
            }
        }
        val md = MessageDigest.getInstance("SHA-256")
        part.inputStream().use { s ->
            val buf = ByteArray(64 * 1024)
            while (true) { val n = s.read(buf); if (n < 0) break; md.update(buf, 0, n) }
        }
        if (md.digest().joinToString("") { "%02x".format(it) } != i.sha256) {
            part.delete()
            throw IOException("The download is damaged")
        }
        if (!part.renameTo(apk(c, i))) throw IOException("Couldn't save the download")
    }

    /** Whether Android will let the next update in without asking. */
    fun silent(c: Context): Boolean {
        if (Build.VERSION.SDK_INT < 31 || prefs(c).getBoolean("asks", false)) return false
        return c.packageManager.getInstallSourceInfo(c.packageName).installingPackageName == c.packageName
    }

    fun setAsks(c: Context, v: Boolean) = prefs(c).edit().putBoolean("asks", v).apply()

    /** Hands the downloaded APK to Android, which checks it is signed with
     *  the same key as this app. [ask]: the person is here to confirm. */
    fun install(c: Context, i: Info, ask: Boolean) {
        val installer = c.packageManager.packageInstaller
        installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }
        val p = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        p.setAppPackageName(c.packageName)
        if (Build.VERSION.SDK_INT >= 31) {
            p.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(p)
        installer.openSession(id).use { s ->
            val f = apk(c, i)
            s.openWrite("app", 0, f.length()).use { out ->
                f.inputStream().use { it.copyTo(out) }
                s.fsync(out)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            val result = PendingIntent.getBroadcast(
                c, id, Intent(c, UpdateReceiver::class.java).putExtra("ask", ask), flags,
            )
            s.commit(result.intentSender)
        }
    }

    fun metered(c: Context) =
        (c.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered

    fun visible(): Boolean {
        val s = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(s)
        return s.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE
    }

    /** Looks for updates twice a day, and once now, on Wi-Fi only. */
    fun schedule(c: Context) {
        val wifi = Constraints.Builder().setRequiredNetworkType(NetworkType.UNMETERED).build()
        val wm = WorkManager.getInstance(c)
        wm.enqueueUniquePeriodicWork(
            "self-update", ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequest.Builder(UpdateWorker::class.java, 12, TimeUnit.HOURS)
                .setConstraints(wifi).setInitialDelay(12, TimeUnit.HOURS).build(),
        )
        wm.enqueueUniqueWork(
            "self-update-now", ExistingWorkPolicy.KEEP,
            OneTimeWorkRequest.Builder(UpdateWorker::class.java).setConstraints(wifi).build(),
        )
    }
}

class UpdateWorker(c: Context, p: WorkerParameters) : Worker(c, p) {
    override fun doWork(): Result {
        val c = applicationContext
        if (!Updater.enabled(c)) return Result.success()
        val end = System.currentTimeMillis() + 8 * 60_000 // Android allows 10 minutes
        try {
            val info = Updater.newer(c) ?: return Result.success()
            Updater.download(c, info, { isStopped })
            if (!Updater.silent(c)) return Result.success() // the app asks when it's opened
            // installing closes the app, so wait until it has been out of sight
            // for a minute (not just a quick look at a brand's site)
            var away = 0
            while (away < 60) {
                if (isStopped || System.currentTimeMillis() > end) return Result.retry()
                Thread.sleep(5000)
                away = if (Updater.visible()) 0 else away + 5
            }
            Updater.install(c, info, ask = false)
            return Result.success()
        } catch (e: Exception) {
            return if (runAttemptCount < 5) Result.retry() else Result.failure()
        }
    }
}

/** What Android says about an install. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                if (!i.getBooleanExtra("ask", false)) {
                    Updater.setAsks(c, true) // this phone wants a tap each time
                    return
                }
                @Suppress("DEPRECATION")
                val confirm = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                c.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            PackageInstaller.STATUS_SUCCESS -> Updater.setAsks(c, false)
            else -> android.util.Log.w("Updater", "Not installed: " + i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE))
        }
    }
}
