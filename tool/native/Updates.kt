package com.luna.notes

import android.app.Activity
import android.app.PendingIntent
import android.content.*
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

private fun ByteArray.hex() = joinToString("") { "%02x".format(it) }
@Suppress("DEPRECATION")
private fun PackageInfo.code() = if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()

@Suppress("DEPRECATION")
private fun PackageInfo.signer(): String {
    val certs = if (Build.VERSION.SDK_INT >= 28) signingInfo!!.apkContentsSigners else signatures!!
    return MessageDigest.getInstance("SHA-256").digest(certs.single().toByteArray()).hex()
}

@Suppress("DEPRECATION")
fun registerUpdates(activity: Activity, messenger: BinaryMessenger) {
    val pm = activity.packageManager
    val prefs = activity.getSharedPreferences("updates", Context.MODE_PRIVATE)
    MethodChannel(messenger, "luna/update").setMethodCallHandler { call, result ->
        when (call.method) {
            "status" -> result.success(prefs.getInt("status", PackageInstaller.STATUS_FAILURE))
            "prepare" -> {
                if (activity.filesDir.usableSpace < 3 * (call.arguments as Number).toLong()) {
                    result.error("SPACE", "Insufficient space", null)
                } else if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
                    try {
                        activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:" + activity.packageName)))
                        result.success(false)
                    } catch (_: ActivityNotFoundException) {
                        result.error("SETTINGS", "Install permission unavailable", null)
                    }
                } else result.success(true)
            }
            "install" -> Thread {
                val installer = pm.packageInstaller
                var sessionId = -1
                try {
                    val apk = File(call.argument<String>("path")!!).canonicalFile
                    require(apk == File(activity.filesDir, "updates/Notes.apk").canonicalFile)
                    val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
                    val current = pm.getPackageInfo(activity.packageName, flags)
                    val next = requireNotNull(pm.getPackageArchiveInfo(apk.path, flags))
                    require(next.packageName == "com.luna.notes" && next.packageName == current.packageName)
                    require(next.code() > current.code() && next.code() == call.argument<Number>("code")!!.toLong())
                    require(next.versionName == call.argument<String>("version"))
                    require(next.signer() == current.signer() &&
                        current.signer() == "283fb9041f4513480f41ad45912ced20f42f3be0a55824ec113d252964ac6fc8")
                    if (Build.VERSION.SDK_INT >= 24) require(next.applicationInfo!!.minSdkVersion <= Build.VERSION.SDK_INT)
                    val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                    params.setAppPackageName(current.packageName)
                    params.setSize(apk.length())
                    if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                    sessionId = installer.createSession(params)
                    installer.openSession(sessionId).use { session ->
                        val digest = MessageDigest.getInstance("SHA-256")
                        session.openWrite("base.apk", 0, apk.length()).use { output ->
                            java.security.DigestInputStream(apk.inputStream(), digest).use { it.copyTo(output) }
                            session.fsync(output)
                        }
                        require(digest.digest().hex() == call.argument<String>("hash"))
                        val intent = Intent(activity, UpdateResult::class.java)
                        val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                        val callback = PendingIntent.getBroadcast(activity, sessionId, intent, PendingIntent.FLAG_UPDATE_CURRENT or mutable)
                        check(prefs.edit().putInt("session", sessionId).putInt("status", PackageInstaller.STATUS_PENDING_USER_ACTION).commit())
                        session.commit(callback.intentSender)
                    }
                    activity.runOnUiThread { result.success(null) }
                } catch (_: Exception) {
                    if (sessionId >= 0) runCatching { installer.abandonSession(sessionId) }
                    activity.runOnUiThread { result.error("INSTALL", "Package verification or install failed", null) }
                }
            }.start()
            else -> result.notImplemented()
        }
    }
}

class UpdateResult : BroadcastReceiver() {
    @Suppress("DEPRECATION")
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences("updates", Context.MODE_PRIVATE)
        if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != prefs.getInt("session", -2)) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        prefs.edit().putInt("status", status).apply()
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
            try {
                context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: RuntimeException) {
                prefs.edit().putInt("status", PackageInstaller.STATUS_FAILURE).apply()
            }
        }
    }
}
