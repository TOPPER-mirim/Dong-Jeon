package com.topper.dongjeon.floating

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.drawable.Drawable
import android.util.TypedValue
import android.view.View
import com.topper.dongjeon.R

/**
 * 플로팅 버튼 한 개 (Figma Circle_UI `14:355`, `14:818`, `14:1401`).
 *
 * Figma 내보내기 PNG에는 캔버스 회색 배경이 같이 찍혀서, 원·그라데이션·빛 번짐은 코드로 그리고
 * 아이콘만 벡터(res/drawable/ic_float_*.xml)로 얹어요. 뷰 크기는 원 + 빛 번짐 여백이에요.
 */
class FloatButtonView(context: Context, val kind: Kind) : View(context) {

    enum class Kind(val diameterDp: Float, val glowDp: Float) {
        /** 기본 버튼: 파란 원 + 눈 (`14:313`) */
        MAIN(46f, 14f),

        /** 메뉴가 펼쳐졌을 때 가운데 닫기 버튼 (`14:356`) */
        CLOSE(46f, 14f),
        VIDEO(44f, 10f),

        /** 녹화 중에 VIDEO 자리에 나오는 정지 버튼 (`43:423`) */
        STOP(44f, 10f),
        CAPTURE(44f, 10f),
        INFO(44f, 10f),
        MORE(44f, 10f),

        /** 드래그하면 화면 아래에 나오는 삭제 영역 (`14:1400`) */
        DELETE(58f, 16f),
    }

    private val density = resources.displayMetrics.density
    private fun dp(v: Float) = v * density

    /** 원 바깥 여백(빛 번짐 자리)까지 합친 한 변 길이 (px) */
    val sizePx: Int = dp(kind.diameterDp + kind.glowDp * 2).toInt()

    /** 삭제 영역 위에 끌어다 놓으려는 중 (`14:1399`): 원이 커지고 빨간 테두리가 두꺼워져요 */
    var highlighted = false
        set(value) {
            if (field == value) return
            field = value
            animate().scaleX(if (value) 1.25f else 1f).scaleY(if (value) 1.25f else 1f).setDuration(120).start()
            invalidate()
        }

    /**
     * 녹화 중이면 경과 시간("00:12"). MAIN 버튼이 작고 흐린 모양(`14:1408`)으로 바뀌고 아래에 시간이 나와요.
     * 녹화 중이 아니면 null.
     */
    var recordingText: String? = null
        set(value) {
            if (field == value) return
            field = value
            invalidate()
        }

    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0xFF888888.toInt()
        textAlign = Paint.Align.CENTER
        textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 8.5f, resources.displayMetrics)
    }
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val icon: Drawable? = when (kind) {
        Kind.MAIN -> R.drawable.ic_float_eyes
        Kind.CLOSE -> R.drawable.ic_float_close
        Kind.VIDEO -> R.drawable.ic_float_video
        Kind.STOP -> null
        Kind.CAPTURE -> R.drawable.ic_float_capture
        Kind.INFO -> R.drawable.ic_float_info
        Kind.MORE -> R.drawable.ic_float_more
        Kind.DELETE -> R.drawable.ic_float_delete
    }?.let { context.getDrawable(it) }

    init {
        // 빛 번짐(setShadowLayer)은 소프트웨어 레이어에서 모든 버전이 같게 그려져요. 뷰가 작아서 부담 없어요.
        setLayerType(LAYER_TYPE_SOFTWARE, null)
        contentDescription = when (kind) {
            Kind.MAIN -> "동전 메뉴 열기"
            Kind.CLOSE -> "메뉴 닫기"
            Kind.VIDEO -> "화면 녹화"
            Kind.STOP -> "녹화 멈추기"
            Kind.CAPTURE -> "화면 캡처"
            Kind.INFO -> "사용 안내"
            Kind.MORE -> "동전 앱 열기"
            Kind.DELETE -> "여기에 놓으면 동전 버튼이 꺼져요"
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(sizePx, sizePx)
    }

    override fun onDraw(canvas: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = dp(kind.diameterDp) / 2f
        fill.shader = null
        fill.clearShadowLayer()
        val recording = kind == Kind.MAIN && recordingText != null
        // 녹화 중: 버튼 전체를 흐리게 (Figma `14:1408`은 약 45% 불투명)
        if (recording) canvas.saveLayerAlpha(0f, 0f, width.toFloat(), height.toFloat(), 115)
        when (kind) {
            Kind.MAIN -> {
                // 파란 빛 번짐 + 가운데가 진한 원형 그라데이션 (#0077FF → #62A9FF → #F8FDFF)
                fill.color = Color.WHITE
                fill.setShadowLayer(dp(9f), 0f, 0f, 0x990077FF.toInt())
                canvas.drawCircle(cx, cy, r, fill)
                fill.clearShadowLayer()
                fill.shader = RadialGradient(cx, cy, r, intArrayOf(0xFF0077FF.toInt(), 0xFF62A9FF.toInt(), 0xFFF8FDFF.toInt()),
                    floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP)
                canvas.drawCircle(cx, cy, r, fill)
            }
            Kind.CLOSE -> {
                fill.color = 0xFF656668.toInt()
                canvas.drawCircle(cx, cy, r, fill)
                stroke.color = Color.WHITE
                stroke.strokeWidth = dp(1.5f)
                canvas.drawCircle(cx, cy, r - stroke.strokeWidth / 2, stroke)
            }
            Kind.STOP -> {
                fill.color = 0xFFFF3355.toInt()
                fill.setShadowLayer(dp(5f), 0f, 0f, 0x66FF3355)
                canvas.drawCircle(cx, cy, r, fill)
                fill.clearShadowLayer()
                fill.color = Color.WHITE
                val half = dp(7f)
                canvas.drawRoundRect(RectF(cx - half, cy - half, cx + half, cy + half), dp(3f), dp(3f), fill)
            }
            Kind.VIDEO, Kind.CAPTURE -> {
                fill.color = 0xFF1A85FF.toInt()
                fill.setShadowLayer(dp(5f), 0f, 0f, 0x661A85FF)
                canvas.drawCircle(cx, cy, r, fill)
            }
            Kind.INFO, Kind.MORE -> {
                fill.color = 0xFFF4F9FF.toInt()
                fill.setShadowLayer(dp(4f), 0f, dp(1f), 0x1F000000)
                canvas.drawCircle(cx, cy, r, fill)
            }
            Kind.DELETE -> {
                fill.color = 0xFFF7F7F7.toInt()
                if (highlighted) fill.setShadowLayer(dp(8f), 0f, 0f, 0x66FF3355)
                canvas.drawCircle(cx, cy, r, fill)
                stroke.color = 0xFFFF3355.toInt()
                stroke.strokeWidth = dp(if (highlighted) 3f else 2f)
                canvas.drawCircle(cx, cy, r - stroke.strokeWidth / 2, stroke)
            }
        }
        // 녹화 중에는 눈을 조금 올리고 아래에 시간을 써요
        val iconY = if (recording) cy - dp(3f) else cy
        icon?.let {
            val w = it.intrinsicWidth
            val h = it.intrinsicHeight
            it.setBounds((cx - w / 2f).toInt(), (iconY - h / 2f).toInt(), (cx + w / 2f).toInt(), (iconY + h / 2f).toInt())
            it.draw(canvas)
        }
        if (recording) {
            canvas.restore()
            // 시간은 흐리게 하지 않아야 읽혀요
            canvas.drawText(recordingText!!, cx, cy + dp(13f), text)
        }
    }
}
