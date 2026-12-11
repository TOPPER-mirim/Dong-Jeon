package com.topper.dongjeon.floating

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.graphics.Point
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.OvershootInterpolator
import android.widget.FrameLayout
import android.widget.Toast
import com.topper.dongjeon.MainActivity
import com.topper.dongjeon.R
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.hypot

/**
 * 다른 앱 위에 떠 있는 「동전」 버튼 (T26, Figma 섹션 `14:1450` Circle_UI).
 *
 * Flutter 오버레이 패키지 대신 네이티브로 만든 이유 (app/README.md "플로팅 버튼"):
 *  - 드래그 중에만 화면 전체에 삭제 영역을 띄우고, 메뉴를 펼치면 화면을 어둡게 하는 등 창을 여러 개 오가야 해요.
 *    패키지는 창 하나의 크기만 바꿀 수 있어 이 동작이 어색해요.
 *  - 캡처(T27)·녹화(T28)의 MediaProjection을 같은 서비스에서 써야 해요.
 *
 * 창 세 개를 써요.
 *  1. 버튼 창: 작은 창 하나. 끌어서 옮기고, 놓으면 가까운 가장자리에 붙어요.
 *  2. 삭제 창: 끄는 동안만, 화면 전체를 어둡게 하고 아래에 삭제 원. 터치는 통과시켜요.
 *  3. 메뉴 창: 버튼을 누르면 화면 전체를 어둡게 하고 녹화·캡처·정보·더보기·닫기. 메뉴 밖을 누르면 접혀요.
 */
class FloatingService : Service() {

    companion object {
        const val ACTION_STOP = "com.topper.dongjeon.floating.STOP"

        /** 캡처 동의 결과 (ProjectionConsentActivity → 서비스) */
        const val ACTION_PROJECTION_RESULT = "com.topper.dongjeon.floating.PROJECTION_RESULT"
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"

        /** 캡처 임시 파일 폴더 (앱 캐시). 분석이 끝나면 지우고, 새로 찍거나 버튼을 끌 때도 비워요 */
        fun captureDir(context: Context) = File(context.cacheDir, "floating_capture")

        /** 앱을 열 때 무엇을 보여 줄지 (MainActivity → Dart `onAction`) */
        const val EXTRA_LAUNCH_ACTION = "dongjeon_floating_action"
        const val LAUNCH_GUIDE = "guide"
        const val LAUNCH_OPEN = "open"

        /** 캡처를 분석해요 (T30). [EXTRA_CAPTURE_PATH]에 캡처 파일 경로 */
        const val LAUNCH_CAPTURE = "capture"

        /** 녹화를 분석해요 (T30). [EXTRA_CAPTURE_PATH]에 녹화 파일 경로 (장면 고르기는 앱에서) */
        const val LAUNCH_RECORD = "record"
        const val EXTRA_CAPTURE_PATH = "dongjeon_capture_path"

        private const val CHANNEL_ID = "floating"
        private const val NOTIFICATION_ID = 1001

        /** 이 시간 동안 안 쓰면 흐려져요 (디자이너 확인 전 가정, docs/design-map.md) */
        private const val IDLE_MS = 4000L
        private const val IDLE_ALPHA = 0.5f

        /** 메뉴 버튼 위치: 메인 버튼 가운데 기준 (dp). Figma `14:790`에서 오른쪽 가장자리에 붙었을 때 값 */
        private val MENU_OFFSETS = listOf(
            FloatButtonView.Kind.VIDEO to Point(-21, -61),
            FloatButtonView.Kind.CAPTURE to Point(-59, -27),
            FloatButtonView.Kind.INFO to Point(-59, 22),
            FloatButtonView.Kind.MORE to Point(-21, 61),
        )

        /** 버튼을 처음 띄울 높이 (dp, Figma `14:270`의 y=180) */
        private const val START_TOP_DP = 180

        /** 삭제 원 가운데가 화면 아래에서 얼마나 위에 있는지 (dp, Figma `14:1007`: 874 - 716 - 29) */
        private const val DELETE_FROM_BOTTOM_DP = 129

        /** 버튼 가운데가 삭제 원 가운데에서 이 거리 안이면 놓았을 때 꺼져요 (dp) */
        private const val DELETE_RADIUS_DP = 64

        /** 녹화 최대 길이. 넘으면 자동으로 멈춰요 (T28. 파일 크기·Dify 한도는 T29에서 확인) */
        private const val MAX_RECORD_MS = 60_000L

        /** 이보다 짧은 녹화는 버려요 */
        private const val MIN_RECORD_MS = 1_000L

        /** 메뉴가 화면 밖으로 나가지 않게 버튼 가운데를 위아래 이만큼 안쪽에 둬요 (dp) */
        private const val EDGE_MARGIN_DP = 96

        @Volatile
        var running = false
            private set

        /** 켜짐·꺼짐이 바뀌면 불러요 (MainActivity가 Dart에 알림). 메인 스레드에서 불려요 */
        var onRunningChanged: ((Boolean) -> Unit)? = null

        fun canDrawOverlays(context: Context) = Settings.canDrawOverlays(context)

        fun start(context: Context) {
            val intent = Intent(context, FloatingService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
            else context.startService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, FloatingService::class.java))
        }
    }

    private lateinit var wm: WindowManager
    private val handler = Handler(Looper.getMainLooper())
    private val density get() = resources.displayMetrics.density
    private fun dp(v: Int) = (v * density).toInt()

    private var bubble: FloatButtonView? = null
    private lateinit var bubbleParams: WindowManager.LayoutParams
    private var deleteRoot: FrameLayout? = null
    private var deleteView: FloatButtonView? = null
    private var menuRoot: FrameLayout? = null

    /** 버튼이 왼쪽 가장자리에 붙어 있는지 (메뉴를 오른쪽으로 펼쳐요) */
    private var dockedLeft = false
    private var snapAnimator: ValueAnimator? = null

    /** 화면 캡처 세션 (T27). 동의를 받은 뒤 버튼을 끌 때까지 유지해요 */
    private var projection: ScreenProjection? = null

    /** 동의를 받으면 바로 할 일 (캡처 또는 녹화) */
    private var pendingAfterConsent: FloatButtonView.Kind? = null
    private var capturing = false

    /** 녹화 중인 파일과 시작 시각 (T28). 녹화 중이 아니면 null */
    private var recordFile: File? = null
    private var recordStartedAt = 0L
    private val recordTick = object : Runnable {
        override fun run() {
            val elapsed = android.os.SystemClock.elapsedRealtime() - recordStartedAt
            if (elapsed >= MAX_RECORD_MS) {
                stopRecord()
                return
            }
            val sec = (elapsed / 1000).toInt()
            bubble?.recordingText = "%02d:%02d".format(sec / 60, sec % 60)
            handler.postDelayed(this, 500)
        }
    }
    private val io = Executors.newSingleThreadExecutor()

    private val fadeOut = Runnable { bubble?.animate()?.alpha(IDLE_ALPHA)?.setDuration(300)?.start() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_PROJECTION_RESULT) {
            onProjectionResult(intent)
            return START_NOT_STICKY
        }
        // startForegroundService로 시작했으면 몇 초 안에 startForeground를 불러야 해요 (끄는 경우에도).
        startForegroundCompat()
        if (intent?.action == ACTION_STOP || !canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (bubble == null) showBubble()
        if (!running) {
            running = true
            onRunningChanged?.invoke(true)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        snapAnimator?.cancel()
        // 녹화 중에 끄면 녹화도 버려요 (캡처 폴더를 통째로 지워요)
        recordFile = null
        projection?.release()
        projection = null
        io.execute { captureDir(this).deleteRecursively() }
        io.shutdown()
        hideMenu()
        hideDelete()
        bubble?.let { removeWindow(it) }
        bubble = null
        running = false
        onRunningChanged?.invoke(false)
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // 화면이 돌아가면 가장자리 위치가 바뀌어요.
        hideMenu()
        projection?.resize()
        bubble?.let { it.post { snapToEdge(animate = false) } }
    }

    // ---------------- 알림 (포그라운드 서비스) ----------------

    /** [withProjection]: 화면 캡처 동의를 받은 뒤. MediaProjection을 만들기 전에 이 타입으로 바꿔야 해요 (Android 14+) */
    private fun startForegroundCompat(withProjection: Boolean = projection != null) {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "떠 있는 동전 버튼", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "동전 버튼이 켜져 있는 동안 보여요"
                    setShowBadge(false)
                })
        }
        val open = PendingIntent.getActivity(this, 0, launchIntent(LAUNCH_OPEN), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, FloatingService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, CHANNEL_ID)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_floating)
            .setContentTitle("동전 버튼이 켜져 있어요")
            .setContentText("가입 화면에서 동전 버튼을 눌러 약관을 확인해요")
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, "끄기", stop).build())
            .build()
        val projectionType = if (withProjection) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else 0
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> startForeground(
                NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE or projectionType)
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && withProjection ->
                startForeground(NOTIFICATION_ID, notification, projectionType)
            else -> startForeground(NOTIFICATION_ID, notification)
        }
    }

    // ---------------- 창 공통 ----------------

    private val overlayType
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun fullScreenParams(touchable: Boolean) = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT, overlayType,
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            (if (touchable) 0 else WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE),
        PixelFormat.TRANSLUCENT,
    ).apply { gravity = Gravity.TOP or Gravity.START }

    private fun removeWindow(view: View) {
        runCatching { wm.removeView(view) }
    }

    /** 화면 크기 (px). 버튼 창 좌표와 같은 기준이에요 (FLAG_LAYOUT_IN_SCREEN) */
    private fun screenSize(): Point =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            wm.currentWindowMetrics.bounds.let { Point(it.width(), it.height()) }
        } else {
            Point().also { @Suppress("DEPRECATION") wm.defaultDisplay.getRealSize(it) }
        }

    private fun View.centerOnScreen(): Point {
        val loc = IntArray(2)
        getLocationOnScreen(loc)
        return Point(loc[0] + width / 2, loc[1] + height / 2)
    }

    // ---------------- 1. 버튼 창 ----------------

    @SuppressLint("ClickableViewAccessibility")
    private fun showBubble() {
        val view = FloatButtonView(this, FloatButtonView.Kind.MAIN)
        val glow = (view.sizePx - dp(46)) / 2
        val screen = screenSize()
        bubbleParams = WindowManager.LayoutParams(
            view.sizePx, view.sizePx, overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            // 원이 오른쪽 가장자리에 닿게 (빛 번짐 여백은 화면 밖으로)
            x = screen.x - view.sizePx + glow
            y = dp(START_TOP_DP) - glow
        }
        view.setOnTouchListener(BubbleTouch())
        wm.addView(view, bubbleParams)
        bubble = view
        scheduleFade()
    }

    private fun scheduleFade() {
        handler.removeCallbacks(fadeOut)
        handler.postDelayed(fadeOut, IDLE_MS)
    }

    private fun wakeUp() {
        handler.removeCallbacks(fadeOut)
        bubble?.animate()?.cancel()
        bubble?.alpha = 1f
    }

    /** 가까운 왼쪽·오른쪽 가장자리로 붙이고, 메뉴가 들어갈 높이 안으로 넣어요 */
    private fun snapToEdge(animate: Boolean = true) {
        val view = bubble ?: return
        val screen = screenSize()
        val glow = (view.sizePx - dp(46)) / 2
        val center = bubbleParams.x + view.sizePx / 2
        dockedLeft = center < screen.x / 2
        val targetX = if (dockedLeft) -glow else screen.x - view.sizePx + glow
        val minY = dp(EDGE_MARGIN_DP) - view.sizePx / 2
        val maxY = screen.y - dp(EDGE_MARGIN_DP) - view.sizePx / 2
        val targetY = bubbleParams.y.coerceIn(minY, maxOf(minY, maxY))
        snapAnimator?.cancel()
        if (!animate) {
            bubbleParams.x = targetX
            bubbleParams.y = targetY
            runCatching { wm.updateViewLayout(view, bubbleParams) }
            return
        }
        val fromX = bubbleParams.x
        val fromY = bubbleParams.y
        snapAnimator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 250
            interpolator = OvershootInterpolator(0.8f)
            addUpdateListener {
                val t = it.animatedValue as Float
                bubbleParams.x = (fromX + (targetX - fromX) * t).toInt()
                bubbleParams.y = (fromY + (targetY - fromY) * t).toInt()
                runCatching { wm.updateViewLayout(view, bubbleParams) }
            }
            start()
        }
    }

    /**
     * 누르면 메뉴, 끌면 이동 + 삭제 영역.
     *
     * 끄는 동안 진짜 버튼 창은 투명하게 두고(터치는 계속 받음), 삭제 창 위에 그린 "그림자 버튼"이 손가락을 따라가요.
     * 버튼 창을 떼었다 붙여 맨 위로 올리면 진행 중인 터치가 취소되고, 삭제 창을 늘 띄워 두면
     * Android 12+의 '신뢰할 수 없는 터치 차단'으로 다른 앱 터치가 막히기 때문이에요.
     */
    private inner class BubbleTouch : View.OnTouchListener {
        private val slop = ViewConfiguration.get(this@FloatingService).scaledTouchSlop
        private var downX = 0f
        private var downY = 0f
        private var startX = 0
        private var startY = 0
        private var startCenter = Point()
        private var dragging = false
        private var overDelete = false

        override fun onTouch(v: View, e: MotionEvent): Boolean {
            val view = bubble ?: return false
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    wakeUp()
                    snapAnimator?.cancel()
                    downX = e.rawX
                    downY = e.rawY
                    startX = bubbleParams.x
                    startY = bubbleParams.y
                    startCenter = view.centerOnScreen()
                    dragging = false
                    overDelete = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - downX
                    val dy = e.rawY - downY
                    if (!dragging && hypot(dx, dy) > slop) {
                        dragging = true
                        showDelete(startCenter)
                        setBubbleAlpha(0f)
                    }
                    if (dragging) {
                        // 놓았을 때 그 자리에 있도록 진짜 창도 같이 옮겨 둬요
                        bubbleParams.x = startX + dx.toInt()
                        bubbleParams.y = startY + dy.toInt()
                        runCatching { wm.updateViewLayout(view, bubbleParams) }
                        val finger = Point(startCenter.x + dx.toInt(), startCenter.y + dy.toInt())
                        val target = deleteCenter()
                        overDelete = target != null &&
                            hypot((finger.x - target.x).toFloat(), (finger.y - target.y).toFloat()) < dp(DELETE_RADIUS_DP)
                        deleteView?.highlighted = overDelete
                        // 삭제 원 위면 그 가운데로 빨려 들어가요 (Figma `14:1399`)
                        moveGhost(if (overDelete && target != null) target else finger)
                    }
                }
                MotionEvent.ACTION_UP -> {
                    if (!dragging) {
                        v.performClick()
                        showMenu()
                    } else if (overDelete) {
                        stopSelf()
                    } else {
                        endDrag()
                    }
                }
                MotionEvent.ACTION_CANCEL -> if (dragging) endDrag()
            }
            return true
        }

        private fun endDrag() {
            hideDelete()
            setBubbleAlpha(1f)
            snapToEdge()
            scheduleFade()
        }
    }

    private fun setBubbleAlpha(alpha: Float) {
        val view = bubble ?: return
        bubbleParams.alpha = alpha
        runCatching { wm.updateViewLayout(view, bubbleParams) }
    }

    // ---------------- 2. 삭제 창 ----------------

    private var ghost: FloatButtonView? = null

    /** [from]: 끌기 시작한 버튼 가운데 (화면 좌표) */
    private fun showDelete(from: Point) {
        if (deleteRoot != null) return
        val root = FrameLayout(this).apply {
            setBackgroundColor(0x6657585A) // 앱의 barrier 색 (AppColors.barrier)
            alpha = 0f
        }
        val del = FloatButtonView(this, FloatButtonView.Kind.DELETE)
        root.addView(del, FrameLayout.LayoutParams(del.sizePx, del.sizePx, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = dp(DELETE_FROM_BOTTOM_DP) - del.sizePx / 2
        })
        val g = FloatButtonView(this, FloatButtonView.Kind.MAIN)
        root.addView(g, FrameLayout.LayoutParams(g.sizePx, g.sizePx))
        wm.addView(root, fullScreenParams(touchable = false))
        root.animate().alpha(1f).setDuration(150).start()
        deleteRoot = root
        deleteView = del
        ghost = g
        moveGhost(from)
    }

    /** 그림자 버튼 가운데를 화면 좌표 [center]에 놓아요 */
    private fun moveGhost(center: Point) {
        val root = deleteRoot ?: return
        val g = ghost ?: return
        val apply = {
            val loc = IntArray(2).also { root.getLocationOnScreen(it) }
            g.translationX = (center.x - loc[0] - g.sizePx / 2).toFloat()
            g.translationY = (center.y - loc[1] - g.sizePx / 2).toFloat()
        }
        if (root.isLaidOut) apply() else root.post(apply)
    }

    private fun deleteCenter(): Point? = deleteView?.takeIf { it.isLaidOut }?.centerOnScreen()

    private fun hideDelete() {
        deleteRoot?.let { removeWindow(it) }
        deleteRoot = null
        deleteView = null
        ghost = null
    }

    // ---------------- 3. 메뉴 창 ----------------

    private fun showMenu() {
        val view = bubble ?: return
        if (menuRoot != null) return
        val anchor = view.centerOnScreen()
        val root = object : FrameLayout(this) {
            // 뒤로 가기로도 접혀요
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    hideMenu()
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }.apply {
            setBackgroundColor(0x6657585A)
            isFocusableInTouchMode = true
            setOnClickListener { hideMenu() } // 메뉴 밖을 누르면 접혀요
        }
        val close = FloatButtonView(this, FloatButtonView.Kind.CLOSE).apply { setOnClickListener { hideMenu() } }
        val recording = recordFile != null
        val buttons = MENU_OFFSETS.map { (k, off) ->
            // 녹화 중에는 녹화 버튼 자리에 정지 버튼 (Figma `43:349`)
            val kind = if (recording && k == FloatButtonView.Kind.VIDEO) FloatButtonView.Kind.STOP else k
            FloatButtonView(this, kind).apply { setOnClickListener { onMenu(kind) } } to off
        }
        for (b in listOf(close) + buttons.map { it.first }) {
            root.addView(b, FrameLayout.LayoutParams(b.sizePx, b.sizePx))
        }
        wm.addView(root, fullScreenParams(touchable = true))
        view.visibility = View.INVISIBLE
        menuRoot = root
        root.post {
            // 창 좌표와 화면 좌표의 차이를 빼서, 메인 버튼이 있던 자리에 닫기 버튼을 놓아요
            val rootLoc = IntArray(2).also { root.getLocationOnScreen(it) }
            val cx = (anchor.x - rootLoc[0]).toFloat()
            val cy = (anchor.y - rootLoc[1]).toFloat()
            close.translationX = cx - close.sizePx / 2f
            close.translationY = cy - close.sizePx / 2f
            for ((b, off) in buttons) {
                val dx = (if (dockedLeft) -off.x else off.x) * density
                val dy = off.y * density
                b.translationX = cx - b.sizePx / 2f
                b.translationY = cy - b.sizePx / 2f
                b.alpha = 0f
                b.scaleX = 0.4f
                b.scaleY = 0.4f
                b.animate().translationXBy(dx).translationYBy(dy).alpha(1f).scaleX(1f).scaleY(1f)
                    .setDuration(180).setInterpolator(OvershootInterpolator(1.2f)).start()
            }
            root.requestFocus()
        }
    }

    private fun hideMenu() {
        val root = menuRoot ?: return
        removeWindow(root)
        menuRoot = null
        bubble?.visibility = View.VISIBLE
        scheduleFade()
    }

    private fun onMenu(kind: FloatButtonView.Kind) {
        hideMenu()
        when (kind) {
            FloatButtonView.Kind.CAPTURE -> requestCapture()
            FloatButtonView.Kind.VIDEO -> requestRecord()
            FloatButtonView.Kind.STOP -> stopRecord()
            // 정보 → 사용 안내, 더보기 → 앱 열기 (디자이너 확인 전 가정, docs/design-map.md)
            FloatButtonView.Kind.INFO -> startActivity(launchIntent(LAUNCH_GUIDE))
            FloatButtonView.Kind.MORE -> startActivity(launchIntent(LAUNCH_OPEN))
            else -> Unit
        }
    }

    // ---------------- 화면 캡처 (T27) ----------------

    private fun requestCapture() {
        if (capturing) return
        if (recordFile != null) {
            Toast.makeText(this, "녹화 중에는 캡처할 수 없어요. 녹화를 먼저 멈춰 주세요", Toast.LENGTH_SHORT).show()
            return
        }
        if (projection?.isActive == true) {
            captureNow()
            return
        }
        askConsent(FloatButtonView.Kind.CAPTURE)
    }

    /** 동의 팝업 (Android 14+는 세션마다 물어봐요. 버튼을 끄기 전까지는 다시 묻지 않아요) */
    private fun askConsent(then: FloatButtonView.Kind) {
        pendingAfterConsent = then
        startActivity(
            Intent(this, ProjectionConsentActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION),
        )
    }

    private fun onProjectionResult(intent: Intent) {
        val code = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
        val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION") intent.getParcelableExtra(EXTRA_RESULT_DATA)
        }
        val wanted = pendingAfterConsent
        pendingAfterConsent = null
        if (code != android.app.Activity.RESULT_OK || data == null) {
            val what = if (wanted == FloatButtonView.Kind.VIDEO) "녹화" else "캡처"
            Toast.makeText(this, "${what}하려면 화면 공유를 허용해 주세요", Toast.LENGTH_SHORT).show()
            return
        }
        // 순서가 중요해요: mediaProjection 타입으로 포그라운드를 바꾼 뒤에 세션을 만들어요.
        startForegroundCompat(withProjection = true)
        projection = runCatching {
            ScreenProjection(this, code, data, onStopped = {
                projection = null
                // 녹화 중에 공유가 멈추면(상태 표시줄에서 중지 등) 거기까지 녹화된 것으로 끝내요
                if (recordFile != null) finishRecord(saved = true)
                startForegroundCompat(withProjection = false)
            })
        }.getOrElse {
            Toast.makeText(this, "화면 캡처를 시작하지 못했어요", Toast.LENGTH_SHORT).show()
            startForegroundCompat(withProjection = false)
            null
        }
        // 동의 팝업이 사라진 뒤에 시작해요
        if (projection != null) when (wanted) {
            FloatButtonView.Kind.CAPTURE -> handler.postDelayed({ captureNow() }, 400)
            FloatButtonView.Kind.VIDEO -> handler.postDelayed({ startRecord() }, 400)
            else -> Unit
        }
    }

    // ---------------- 화면 녹화 (T28) ----------------

    private fun requestRecord() {
        if (recordFile != null || capturing) return
        if (projection?.isActive == true) startRecord() else askConsent(FloatButtonView.Kind.VIDEO)
    }

    /** 녹화 시작: 메인 버튼이 작고 흐린 모양 + 시간으로 바뀌어요 (Figma `14:1408`) */
    private fun startRecord() {
        val p = projection ?: return
        val dir = captureDir(this)
        dir.deleteRecursively()
        dir.mkdirs()
        val file = File(dir, "record_${System.currentTimeMillis()}.mp4")
        try {
            p.startRecording(file)
        } catch (e: Exception) {
            file.delete()
            Toast.makeText(this, "화면 녹화를 시작하지 못했어요", Toast.LENGTH_SHORT).show()
            return
        }
        recordFile = file
        recordStartedAt = android.os.SystemClock.elapsedRealtime()
        wakeUp() // 녹화 중 모양이 이미 흐려서 따로 흐리게 하지 않아요
        bubble?.recordingText = "00:00"
        handler.post(recordTick)
        Toast.makeText(this, "녹화를 시작해요. 약관을 천천히 끝까지 스크롤해 주세요", Toast.LENGTH_LONG).show()
    }

    private fun stopRecord() {
        if (recordFile == null) return
        finishRecord(saved = projection?.stopRecording() == true)
    }

    /** 녹화가 끝났을 때 공통: 모양을 되돌리고 결과를 알려요 */
    private fun finishRecord(saved: Boolean) {
        val file = recordFile ?: return
        recordFile = null
        handler.removeCallbacks(recordTick)
        bubble?.recordingText = null
        scheduleFade()
        val elapsed = android.os.SystemClock.elapsedRealtime() - recordStartedAt
        if (!saved || elapsed < MIN_RECORD_MS || !file.isFile || file.length() == 0L) {
            file.delete()
            Toast.makeText(this, "녹화가 너무 짧아요. 다시 녹화해 주세요", Toast.LENGTH_SHORT).show()
            return
        }
        // 앱을 앞으로 가져와 장면 고르기 → 확인 → 분석 → 결과 (T30). 영상은 장면을 꺼낸 뒤 앱이 지워요
        startActivity(launchIntent(LAUNCH_RECORD).putExtra(EXTRA_CAPTURE_PATH, file.absolutePath))
    }

    /** 버튼을 숨기고 → 찍고 → 다시 보여 줘요. 캡처에는 버튼이 찍히지 않아요 */
    private fun captureNow() {
        val p = projection ?: return
        if (capturing) return
        capturing = true
        hideMenu()
        setBubbleAlpha(0f)
        p.capture { bitmap ->
            setBubbleAlpha(1f)
            scheduleFade()
            if (bitmap == null) {
                capturing = false
                Toast.makeText(this, "캡처하지 못했어요. 다시 눌러 주세요", Toast.LENGTH_SHORT).show()
                return@capture
            }
            io.execute {
                val file = runCatching { saveCapture(bitmap) }.getOrNull()
                bitmap.recycle()
                handler.post {
                    capturing = false
                    when {
                        file == null -> Toast.makeText(this, "캡처를 저장하지 못했어요", Toast.LENGTH_SHORT).show()
                        // 앱을 앞으로 가져와 확인 → 분석 → 결과 (T30). 버튼은 그대로 떠 있어요
                        else -> startActivity(
                            launchIntent(LAUNCH_CAPTURE).putExtra(EXTRA_CAPTURE_PATH, file.absolutePath),
                        )
                    }
                }
            }
        }
    }

    /** 앱 캐시에 PNG 한 장. 이전 캡처는 지워요 (기기에 캡처를 남기지 않는 원칙) */
    private fun saveCapture(bitmap: Bitmap): File {
        val dir = captureDir(this)
        dir.deleteRecursively()
        dir.mkdirs()
        val file = File(dir, "capture_${System.currentTimeMillis()}.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return file
    }

    /** 앱을 앞으로 가져와요. 다른 앱 위에 그리기 권한이 있으면 백그라운드에서도 열 수 있어요 */
    private fun launchIntent(action: String) = Intent(this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        .putExtra(EXTRA_LAUNCH_ACTION, action)
}
