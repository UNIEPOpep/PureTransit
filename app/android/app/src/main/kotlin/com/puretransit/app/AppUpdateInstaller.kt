package com.puretransit.app

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.lang.ref.WeakReference
import java.security.MessageDigest
import kotlin.concurrent.thread

/** 显式回调，清单中不导出。安装结果可能比原 Flutter 进程活得更久。 */
class AppInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        if (id < 0 || intent.action != action(context, id)) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val current = owner?.get()
        if (current == null || !current.owns(id)) {
            // 旧进程已退出时不从后台启动安装界面。重启后以实际版本为准。
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) abandon(context, id)
            return
        }
        current.onStatus(status, intent)
    }

    companion object {
        internal var owner: WeakReference<AppUpdateInstaller>? = null
        internal fun action(context: Context, id: Int) = "${context.packageName}.INSTALL_RESULT.$id"

        internal fun abandon(context: Context, id: Int) {
            try {
                context.packageManager.packageInstaller.abandonSession(id)
            } catch (_: RuntimeException) {
                // 系统可能已结束或回收会话，不能在失败处理时再崩溃。
            }
        }
    }
}

/** 只接受本应用私有缓存中的同包名、同证书、更高版本码安装包。 */
internal class AppUpdateInstaller(private val activity: Activity) {
    var foreground = false
    // Android 的缓存根可能有系统别名。只解析可信根，保留对子目录和 APK 链接的检查。
    private val directory get() = File(activity.cacheDir.canonicalFile, "app-updates")
    private val handler = Handler(Looper.getMainLooper())
    private var reply: MethodChannel.Result? = null
    private var sessionId: Int? = null
    private var confirmationShown = false
    private val timeout = Runnable { finish("timeout", abandon = true) }
    private val canShow get() = foreground && !activity.isFinishing && !activity.isDestroyed

    fun owns(id: Int) = sessionId == id && reply != null

    fun cachePath(): String? = try {
        directory.takeIf { (it.isDirectory || it.mkdirs()) && it.canonicalFile == it }?.path
    } catch (_: IOException) {
        null // 无法确认缓存目录时不允许下载。
    } catch (_: SecurityException) {
        null // Flutter 显示缓存不可用，不回传本地路径。
    }

    fun openSettings(): Boolean {
        if (!canShow || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.fromParts("package", activity.packageName, null)))
            true
        } catch (_: RuntimeException) {
            false // 厂商可能禁用单来源设置页，交由界面提示手动授权。
        }
    }

    fun install(arguments: Any?, result: MethodChannel.Result) {
        val args = arguments as? Map<*, *>
        val version = args?.get("version") as? String
        val size = args?.get("size") as? Int
        val hash = args?.get("sha256") as? String
        if (hash == null || !hash.matches(Regex("[0-9a-f]{64}")) || version == null ||
            size == null || size !in 1..268435456 || reply != null
        ) {
            result.success("integrity")
            return
        }
        if (!canShow) {
            result.success("background")
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !activity.packageManager.canRequestPackageInstalls()
        ) {
            result.success("permission")
            return
        }
        reply = result
        thread(name = "app-update-stage") {
            val installer = activity.packageManager.packageInstaller
            var id: Int? = null
            val error = try {
                val apk = File(directory, "$hash.apk")
                val invalid = verifyIdentity(apk, size.toLong(), version)
                if (invalid != null) invalid else {
                    val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
                        setAppPackageName(activity.packageName)
                        setSize(size.toLong())
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                        }
                    }
                    val created = installer.createSession(params)
                    id = created
                    installer.openSession(created).use { session ->
                        stage(session, apk, size.toLong(), hash)
                    }
                }
            } catch (_: IOException) {
                "storage" // 缓存被回收或系统暂存失败，禁止提交未完整写入的会话。
            } catch (_: SecurityException) {
                "blocked"
            } catch (_: RuntimeException) {
                "unavailable"
            }
            activity.runOnUiThread {
                val created = id
                if (reply !== result) {
                    if (created != null) AppInstallReceiver.abandon(activity, created)
                    return@runOnUiThread
                }
                sessionId = created
                when {
                    error != null -> finish(error, abandon = true)
                    created == null -> finish("unavailable")
                    !canShow -> finish("background", abandon = true)
                    else -> commit(installer, created)
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun verifyIdentity(apk: File, size: Long, version: String): String? {
        if (!apk.isFile || apk.length() != size || apk.canonicalFile != apk.absoluteFile) {
            return "integrity"
        }
        val manager = activity.packageManager
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else PackageManager.GET_SIGNATURES
        val incoming = manager.getPackageArchiveInfo(apk.path, flags) ?: return "integrity"
        if (incoming.packageName != activity.packageName) return "package"
        val current = manager.getPackageInfo(activity.packageName, flags)
        fun PackageInfo.code() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            longVersionCode
        } else versionCode.toLong()
        if (incoming.versionName != version || incoming.code() <= current.code()) return "version"
        fun PackageInfo.certificates() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            signingInfo?.apkContentsSigners?.toSet()
        } else signatures?.toSet()
        val installed = current.certificates()
        if (installed.isNullOrEmpty() || incoming.certificates() != installed) return "signature"
        return null
    }

    // 摘要针对交给系统的同一份字节。写入、同步、关闭并核对完毕后才能提交。
    private fun stage(session: PackageInstaller.Session, apk: File, size: Long, expected: String): String? {
        val digest = MessageDigest.getInstance("SHA-256")
        var written = 0L
        apk.inputStream().buffered().use { input ->
            session.openWrite("base.apk", 0L, size).use { output ->
                val buffer = ByteArray(65536)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    written += count
                    if (written > size) return "integrity"
                    output.write(buffer, 0, count)
                    digest.update(buffer, 0, count)
                }
                session.fsync(output)
            }
        }
        val actual = digest.digest().joinToString("") { "%02x".format(it) }
        return if (written == size && actual == expected) null else "integrity"
    }

    private fun commit(installer: PackageInstaller, id: Int) {
        try {
            // 系统需要填入状态和确认 Intent；显式限定接收器及会话，不用隐式可变广播。
            val target = Intent(activity, AppInstallReceiver::class.java)
                .setAction(AppInstallReceiver.action(activity, id))
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
            val receiver = PendingIntent.getBroadcast(activity, id, target, flags)
            AppInstallReceiver.owner = WeakReference(this)
            handler.postDelayed(timeout, 10 * 60 * 1000L)
            installer.openSession(id).use { it.commit(receiver.intentSender) }
        } catch (_: Exception) {
            finish("unavailable", abandon = true)
        }
    }

    @Suppress("DEPRECATION")
    fun onStatus(status: Int, intent: Intent) {
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            if (confirmationShown) return
            if (!canShow) return finish("background", abandon = true)
            val confirmation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
            } else intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (confirmation == null) return finish("unavailable", abandon = true)
            try {
                activity.startActivity(confirmation)
                confirmationShown = true
            } catch (_: RuntimeException) {
                finish("unavailable", abandon = true)
            }
            return
        }
        finish(when (status) {
            PackageInstaller.STATUS_SUCCESS -> "requested"
            PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
            PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
            PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
            PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
            PackageInstaller.STATUS_FAILURE_INVALID -> "invalid"
            PackageInstaller.STATUS_FAILURE_TIMEOUT -> "timeout"
            else -> "unavailable"
        })
    }

    private fun finish(status: String, abandon: Boolean = false) {
        handler.removeCallbacks(timeout)
        val id = sessionId
        val callback = reply
        reply = null
        sessionId = null
        confirmationShown = false
        if (AppInstallReceiver.owner?.get() === this) AppInstallReceiver.owner = null
        if (abandon && id != null) AppInstallReceiver.abandon(activity, id)
        callback?.success(status)
    }

    fun dispose() {
        // 已交给系统的安装不因 Activity 被回收而被误判成功。
        finish("unavailable", abandon = !confirmationShown)
    }
}
