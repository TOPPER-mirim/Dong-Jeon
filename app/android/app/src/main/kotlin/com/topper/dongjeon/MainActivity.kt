package com.topper.dongjeon

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.topper.dongjeon.floating.FloatingService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    /** 플로팅 메뉴로 앱을 열었을 때의 동작. Dart가 준비되면 가져가요 (`takeLaunchAction`) */
    private var pendingAction: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = intent?.getStringExtra(FloatingService.EXTRA_LAUNCH_ACTION)
        // 플로팅 버튼 (T26). Dart 쪽은 lib/floating/floating_button.dart
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dongjeon/floating")
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(FloatingService.canDrawOverlays(this))
                "openPermissionSettings" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "start" -> {
                    if (!FloatingService.canDrawOverlays(this)) {
                        result.success(false)
                    } else {
                        requestNotificationPermission()
                        FloatingService.start(this)
                        result.success(true)
                    }
                }
                "stop" -> {
                    FloatingService.stop(this)
                    result.success(null)
                }
                "isRunning" -> result.success(FloatingService.running)
                "takeLaunchAction" -> {
                    result.success(pendingAction)
                    pendingAction = null
                }
                else -> result.notImplemented()
            }
        }
        FloatingService.onRunningChanged = { running -> ch.invokeMethod("onRunningChanged", running) }
        channel = ch
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        FloatingService.onRunningChanged = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra(FloatingService.EXTRA_LAUNCH_ACTION) ?: return
        channel?.invokeMethod("onAction", action) ?: run { pendingAction = action }
    }

    /** 알림이 없어도 버튼은 떠요. 끄기 알림을 보여 주려고 한 번 물어봐요 (Android 13+) */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0)
        }
    }
}
