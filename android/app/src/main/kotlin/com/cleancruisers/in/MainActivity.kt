package com.cleancruisers.`in`

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Google Places calls send the app's package and signing SHA-1, so a
        // Maps key restricted to this app works over plain HTTPS too.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cleancruisers/app_id")
            .setMethodCallHandler { call, result ->
                if (call.method == "signature") {
                    result.success(mapOf("package" to packageName, "sha1" to signingSha1()))
                } else {
                    result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun signingSha1(): String? = try {
        val sig = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                .signingInfo?.apkContentsSigners?.firstOrNull()
        } else {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                .signatures?.firstOrNull()
        }
        sig?.let {
            MessageDigest.getInstance("SHA-1").digest(it.toByteArray())
                .joinToString("") { b -> "%02X".format(b) }
        }
    } catch (e: Exception) {
        null
    }
}
