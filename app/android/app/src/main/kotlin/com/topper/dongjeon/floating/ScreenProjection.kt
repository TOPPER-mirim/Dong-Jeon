package com.topper.dongjeon.floating

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.graphics.Point
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import java.io.File

/**
 * 화면 캡처(T27)·녹화(T28)용 MediaProjection 세션.
 *
 * Android 14부터 동의(`createScreenCaptureIntent`) 한 번으로 VirtualDisplay를 한 번만 만들 수 있어요.
 * 그래서 동의를 받으면 VirtualDisplay를 계속 켜 두고, 캡처할 때마다 가장 최근 화면을 꺼내요.
 * 사용자가 상태 표시줄에서 공유를 멈추거나 버튼을 끄면 세션이 끝나고, 다음 캡처 때 다시 물어봐요.
 */
class ScreenProjection(
    private val context: Context,
    resultCode: Int,
    data: Intent,
    /** 세션이 끝났을 때 (사용자가 공유 중지, 화면 잠금 등) */
    private val onStopped: () -> Unit,
) {
    companion object {
        /** 캡처 버튼을 숨긴 뒤 이 시간이 지난 화면을 써요 (버튼이 찍히지 않게) */
        private const val HIDE_SETTLE_MS = 120L

        /** 그래도 새 화면이 안 오면 이 시간 뒤에 가장 최근 화면을 써요 */
        private const val FRAME_TIMEOUT_MS = 700L

        /**
         * 녹화 설정 (T28). 스크롤하는 약관 글자가 읽힐 만큼만: 짧은 변 720px, 15fps, 1.5Mbps → 60초에 약 11MB.
         * 실기기에서 파일 크기·업로드 시간을 재고 app/README.md에 기록해요 (T29에서 Dify 한도와 같이 조정).
         */
        private const val RECORD_SHORT_SIDE = 720
        private const val RECORD_FPS = 15
        private const val RECORD_BITRATE = 1_500_000
    }

    private val handler = Handler(Looper.getMainLooper())
    private val projection: MediaProjection
    private var reader: ImageReader
    private var display: VirtualDisplay
    private var size: Point

    /** 가장 최근 화면 한 장. 새 화면이 오면 이전 것을 닫아요 */
    private var latest: Image? = null

    /** 캡처를 기다리는 중: 이 시각(System.nanoTime) 이후의 화면이 오면 넘겨요 */
    private var waiting: ((Bitmap?) -> Unit)? = null
    private var waitAfterNanos = 0L

    var isActive = true
        private set

    /** 녹화 중이면 녹화기. 녹화하는 동안은 화면이 녹화기로 가서 캡처할 수 없어요 */
    private var recorder: MediaRecorder? = null
    val isRecording get() = recorder != null

    init {
        val mpm = context.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        projection = mpm.getMediaProjection(resultCode, data)
            ?: throw IllegalStateException("캡처 동의 결과로 세션을 만들지 못했어요")
        // Android 14+: VirtualDisplay를 만들기 전에 콜백을 등록해야 해요.
        projection.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                // 우리가 먼저 release()한 경우(버튼 끄기)는 알리지 않아요.
                if (!isActive) return
                release()
                onStopped()
            }
        }, handler)
        size = screenSize()
        reader = newReader(size)
        display = projection.createVirtualDisplay(
            "dongjeon-capture", size.x, size.y, context.resources.displayMetrics.densityDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, reader.surface, null, handler,
        ) ?: throw IllegalStateException("캡처용 화면을 만들지 못했어요")
    }

    private fun screenSize(): Point {
        val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            wm.currentWindowMetrics.bounds.let { Point(it.width(), it.height()) }
        } else {
            Point().also { @Suppress("DEPRECATION") wm.defaultDisplay.getRealSize(it) }
        }
    }

    private fun newReader(s: Point): ImageReader =
        ImageReader.newInstance(s.x, s.y, PixelFormat.RGBA_8888, 2).apply {
            setOnImageAvailableListener({ r ->
                val img = runCatching { r.acquireLatestImage() }.getOrNull() ?: return@setOnImageAvailableListener
                latest?.close()
                latest = img
                if (waiting != null && img.timestamp > waitAfterNanos) deliver()
            }, handler)
        }

    /** 화면이 돌아가면 크기를 맞춰요 (녹화 중에는 그대로) */
    fun resize() {
        if (!isActive || isRecording) return
        val s = screenSize()
        if (s == size) return
        size = s
        latest?.close()
        latest = null
        val old = reader
        reader = newReader(s)
        display.resize(s.x, s.y, context.resources.displayMetrics.densityDpi)
        display.surface = reader.surface
        old.close()
    }

    /**
     * 지금 화면을 한 장 찍어요. 부르기 전에 플로팅 버튼을 숨겨 두세요.
     * 숨긴 뒤에 그려진 화면을 기다렸다가 넘겨요. 실패하면 null.
     */
    fun capture(onResult: (Bitmap?) -> Unit) {
        if (!isActive || isRecording) return onResult(null)
        handler.postDelayed({
            waitAfterNanos = System.nanoTime()
            waiting = onResult
            // 화면이 그대로면 새 화면이 오지 않아요. 그때는 숨긴 뒤라 최근 화면을 써도 돼요.
            handler.postDelayed({ if (waiting != null) deliver() }, FRAME_TIMEOUT_MS)
        }, HIDE_SETTLE_MS)
    }

    private fun deliver() {
        val cb = waiting ?: return
        waiting = null
        val img = latest
        cb(img?.let { runCatching { it.toBitmap() }.getOrNull() })
    }

    private fun Image.toBitmap(): Bitmap {
        val plane = planes[0]
        val pixelStride = plane.pixelStride
        val rowPadding = plane.rowStride - pixelStride * width
        // 줄 끝에 여백이 있을 수 있어 넓게 만든 뒤 잘라요.
        val wide = Bitmap.createBitmap(width + rowPadding / pixelStride, height, Bitmap.Config.ARGB_8888)
        wide.copyPixelsFromBuffer(plane.buffer.rewind())
        return if (wide.width == width) wide else Bitmap.createBitmap(wide, 0, 0, width, height).also { wide.recycle() }
    }

    // ---------------- 녹화 (T28) ----------------

    /** 짧은 변을 [RECORD_SHORT_SIDE]로 줄인 크기. 인코더가 받기 쉽게 16의 배수로 맞춰요 */
    private fun recordSize(): Point {
        val shortSide = minOf(size.x, size.y)
        val scale = minOf(1f, RECORD_SHORT_SIDE.toFloat() / shortSide)
        fun even16(v: Float) = maxOf(16, (v / 16).toInt() * 16)
        return Point(even16(size.x * scale), even16(size.y * scale))
    }

    /** [file]에 녹화를 시작해요 (소리 없음). 실패하면 예외 */
    fun startRecording(file: File) {
        check(isActive && !isRecording) { "녹화를 시작할 수 없는 상태예요" }
        val s = recordSize()
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(context)
        else @Suppress("DEPRECATION") MediaRecorder()
        try {
            r.setVideoSource(MediaRecorder.VideoSource.SURFACE)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setVideoEncoder(MediaRecorder.VideoEncoder.H264)
            r.setVideoSize(s.x, s.y)
            r.setVideoFrameRate(RECORD_FPS)
            r.setVideoEncodingBitRate(RECORD_BITRATE)
            r.setOutputFile(file.absolutePath)
            r.prepare()
            // 같은 VirtualDisplay를 녹화기로 돌려요 (Android 14+는 VirtualDisplay를 새로 만들 수 없어요)
            display.resize(s.x, s.y, context.resources.displayMetrics.densityDpi)
            display.surface = r.surface
            r.start()
        } catch (e: Exception) {
            r.release()
            backToReader()
            throw e
        }
        recorder = r
    }

    /** 녹화를 멈춰요. 파일이 제대로 만들어졌으면 true (너무 짧으면 false) */
    fun stopRecording(): Boolean {
        val r = recorder ?: return false
        recorder = null
        val ok = runCatching { r.stop() }.isSuccess
        r.release()
        backToReader()
        return ok
    }

    /** 녹화가 끝나면 다시 캡처용으로 */
    private fun backToReader() {
        if (!isActive) return
        size = screenSize()
        latest?.close()
        latest = null
        val old = reader
        reader = newReader(size)
        display.resize(size.x, size.y, context.resources.displayMetrics.densityDpi)
        display.surface = reader.surface
        old.close()
    }

    fun release() {
        if (!isActive) return
        recorder?.let { r ->
            recorder = null
            runCatching { r.stop() }
            r.release()
        }
        isActive = false
        waiting?.invoke(null)
        waiting = null
        handler.removeCallbacksAndMessages(null)
        latest?.close()
        latest = null
        runCatching { display.release() }
        runCatching { reader.close() }
        runCatching { projection.stop() }
    }
}
