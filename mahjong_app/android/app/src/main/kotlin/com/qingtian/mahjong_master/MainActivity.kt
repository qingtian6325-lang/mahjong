package com.qingtian.mahjong_master

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.qingtian.mahjong/platform")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> {
                        try {
                            val pInfo = packageManager.getPackageInfo(packageName, 0)
                            val verName = pInfo.versionName ?: "4.2.0"
                            val buildNum = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pInfo.longVersionCode.toString()
                            } else {
                                @Suppress("DEPRECATION")
                                pInfo.versionCode.toString()
                            }
                            result.success(mapOf("version" to verName, "build" to buildNum))
                        } catch (_: Exception) {
                            result.success(mapOf("version" to "4.2.0", "build" to "1"))
                        }
                    }

                    "openUrl" -> {
                        val rawUrl = call.argument<String>("url")
                        if (!rawUrl.isNullOrBlank()) {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl))
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
