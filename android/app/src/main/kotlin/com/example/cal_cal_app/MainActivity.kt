package com.example.cal_cal_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // lib/notification_permission.dart 의 NotificationPermission.openSettings.
        // iOS 는 url_launcher 로 app-settings: 를 열고, Android 는 이 채널로 연다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cal_cal_app/system_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> {
                        openNotificationSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // 이 앱의 알림 설정 화면. 열 수 없는 기기에서는 앱 정보 화면으로 간다.
    private fun openNotificationSettings() {
        val appDetails = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null),
        )
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            appDetails
        }
        try {
            startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            startActivity(appDetails)
        }
    }
}
