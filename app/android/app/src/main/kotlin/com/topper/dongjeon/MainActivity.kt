package com.topper.dongjeon

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.topper.dongjeon.floating.FloatingService
import com.topper.dongjeon.floating.RecordFrames
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    /** 녹화 영상 풀기처럼 오래 걸리는 일 (화면이 멈추지 않게) */
    private val worker = Executors.newSingleThreadExecutor()

    /** 플로팅 메뉴로 앱을 열었을 때의 동작. Dart가 준비되면 가져가요 (`takeLaunchAction`) */
    private var pendingAction: Map<String, String?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = intent?.let(::launchAction)
        // 플로팅 버튼 (T26, T30). Dart 쪽은 lib/floating/floating_button.dart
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
                // 캡처 파일을 읽고 바로 지워요 (T30). 기기에 캡처를 남기지 않아요
                "readCapture" -> result.success(captureFile(call.argument<String>("path"))?.let { f ->
                    runCatching { f.readBytes() }.getOrNull().also { f.delete() }
                })
                "deleteCapture" -> {
                    captureFile(call.argument<String>("path"))?.delete()
                    result.success(null)
                }
                // 녹화에서 장면 후보를 꺼내요 (T30). 고르기는 Dart가 해요
                "readRecordCandidates" -> {
                    val f = captureFile(call.argument<String>("path"))
                    val everyMs = call.argument<Int>("everyMs") ?: 250
                    val width = call.argument<Int>("width") ?: 192
                    if (f == null) result.success(null) else runInBackground(result) {
                        val c = RecordFrames.readCandidates(f, everyMs * 1000L, width)
                        mapOf("times" to c.timesUs, "width" to c.width, "height" to c.height, "pixels" to c.pixels)
                    }
                }
                // 고른 장면을 PNG로 꺼내고 영상은 지워요 (기기에 녹화를 남기지 않아요)
                "extractRecordFrames" -> {
                    val f = captureFile(call.argument<String>("path"))
                    val times = call.argument<List<Number>>("times").orEmpty().map { it.toLong() }
                    if (f == null) result.success(null) else runInBackground(result) {
                        try {
                            RecordFrames.extractFrames(f, times)
                        } finally {
                            f.delete()
                        }
                    }
                }
                // 결과를 본 뒤 가입하던 앱으로 돌아가요. 플로팅 버튼은 그대로 떠 있어요
                "moveToBack" -> result.success(moveTaskToBack(true))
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

    /** [work]를 뒤에서 하고 결과를 돌려줘요. 실패하면 null (Dart가 안내해요) */
    private fun runInBackground(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            val value = runCatching(work).getOrNull()
            runOnUiThread { result.success(value) }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = launchAction(intent) ?: return
        channel?.invokeMethod("onAction", action) ?: run { pendingAction = action }
    }

    private fun launchAction(intent: Intent): Map<String, String?>? {
        val action = intent.getStringExtra(FloatingService.EXTRA_LAUNCH_ACTION) ?: return null
        // 같은 인텐트로 다시 만들어져도(화면 회전 등) 한 번만 처리해요
        intent.removeExtra(FloatingService.EXTRA_LAUNCH_ACTION)
        return mapOf("action" to action, "path" to intent.getStringExtra(FloatingService.EXTRA_CAPTURE_PATH))
    }

    /** 캡처 폴더 안의 파일만 읽고 지워요 (다른 경로는 무시) */
    private fun captureFile(path: String?): File? {
        val f = File(path ?: return null).canonicalFile
        val dir = FloatingService.captureDir(this).canonicalFile
        return f.takeIf { it.parentFile == dir && it.isFile }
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
