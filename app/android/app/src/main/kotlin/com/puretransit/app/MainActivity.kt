package com.puretransit.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updates by lazy { AppUpdateInstaller(this) }

    override fun onResume() {
        super.onResume()
        updates.foreground = true
    }

    override fun onPause() {
        updates.foreground = false
        super.onPause()
    }
    override fun onDestroy() {
        updates.dispose()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "puretransit/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openGitHub" -> result.success(openGitHub(call.arguments as? String))
                    "runtimeInfo" -> result.success(runtimeInfo())
                    "appUpdateDirectory" -> result.success(updates.cachePath())
                    "openAppInstallSettings" -> result.success(updates.openSettings())
                    "installAppUpdate" -> updates.install(call.arguments, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun openGitHub(address: String?): Boolean {
        val uri = Uri.parse(address ?: return false)
        if (uri.scheme != "https" || uri.encodedAuthority != listOf("github", "com").joinToString(".") ||
            uri.encodedPath !in setOf("/UNIEPOpep", "/UNIEPOpep/PureTransit") ||
            uri.query != null || uri.fragment != null
        ) return false

        // 部分设备在多屏协同时把普通 VIEW 交给电脑助手，声明网页类型才会交给浏览器。
        val intent = Intent(Intent.ACTION_VIEW).addCategory(Intent.CATEGORY_BROWSABLE)
            .setDataAndType(uri, "text/html")
        return try {
            try {
                startActivity(intent)
            } catch (_: ActivityNotFoundException) {
                // 兼容只注册了网页协议、没有注册 HTML 类型的浏览器。
                intent.data = uri
                intent.selector = Intent(Intent.ACTION_VIEW, Uri.parse("https:"))
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                startActivity(intent)
            }
            true
        } catch (_: ActivityNotFoundException) {
            false // 没有可用浏览器，Flutter 提供手动复制地址。
        } catch (_: SecurityException) {
            false // 系统策略禁止外跳，同样提供复制，不输出带网址的异常。
        }
    }

    @Suppress("DEPRECATION")
    private fun runtimeInfo(): Map<String, String> {
        // 只读自身的安装版本和通用机型信息，不读取序列号、设备 ID 或系统指纹。
        val fields = mutableMapOf(
            "android" to Build.VERSION.RELEASE,
            "api" to Build.VERSION.SDK_INT.toString(),
            "brand" to Build.BRAND,
            "model" to Build.MODEL,
        )
        Build.SUPPORTED_ABIS.firstOrNull()?.let { fields["abi"] = it }
        try {
            val info = packageManager.getPackageInfo(packageName, 0)
            info.versionName?.takeIf { it.isNotBlank() }?.let { fields["version"] = it }
        } catch (_: PackageManager.NameNotFoundException) {
            // 缺版本时页面明确标注内置版本，其余字段仍可复制。
        }
        return fields
    }

    // Flutter 已经尝试弹出页面。只有到达根任务才退到桌面，避免销毁引擎和页面状态。
    // 非根任务或系统拒绝移动时仍走默认返回，不拦截应用内的返回导航。
    override fun popSystemNavigator(): Boolean =
        (isTaskRoot && moveTaskToBack(false)) || super.popSystemNavigator()
}
