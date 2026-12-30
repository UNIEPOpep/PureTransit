package com.puretransit.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import kotlin.concurrent.thread

/** 只安装本应用私有缓存中的同签名升级包。拒绝路径参数和降级。 */
internal class AppUpdateInstaller(private val activity: Activity) {
    var foreground = false
    private var verifying = false
    private val directory get() = File(activity.cacheDir, "app-updates")

    fun cachePath(): String? = try {
        directory.takeIf { it.isDirectory || it.mkdirs() }?.absolutePath
    } catch (_: SecurityException) {
        null // Flutter 显示缓存不可用，不回传本地路径。
    }

    fun openSettings(): Boolean {
        if (!foreground || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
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
            size == null || size !in 1..268435456 || verifying
        ) {
            result.success("integrity")
            return
        }
        if (!foreground) {
            result.success("background")
            return
        }
        verifying = true
        val apk = File(directory, "$hash.apk")
        thread(name = "app-update-verify") {
            val error = try {
                verify(apk, hash, size.toLong(), version)
            } catch (_: Exception) {
                "integrity" // 缓存可能被系统回收；无法确认的文件一律不交接。
            }
            activity.runOnUiThread {
                verifying = false
                result.success(error ?: requestInstall(apk))
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun verify(apk: File, expected: String, size: Long, version: String): String? {
        if (!apk.isFile || apk.length() != size || apk.canonicalFile != apk.absoluteFile) {
            return "integrity"
        }
        val digest = MessageDigest.getInstance("SHA-256")
        apk.inputStream().buffered().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        if (digest.digest().joinToString("") { "%02x".format(it) } != expected) return "integrity"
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

    private fun requestInstall(apk: File): String {
        if (!foreground || activity.isFinishing || activity.isDestroyed) return "background"
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !activity.packageManager.canRequestPackageInstalls()
            ) return "permission"
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", apk)
            activity.startActivity(Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            "requested"
        } catch (_: RuntimeException) {
            "unavailable" // 系统策略、安装器缺失或临时授权失败，均不可报告安装成功。
        }
    }
}
