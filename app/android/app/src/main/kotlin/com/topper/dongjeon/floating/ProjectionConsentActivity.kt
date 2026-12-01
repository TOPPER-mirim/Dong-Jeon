package com.topper.dongjeon.floating

import android.app.Activity
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Bundle

/**
 * 화면 캡처 동의 팝업만 띄우는 투명한 화면 (T27).
 *
 * 동의 팝업은 Activity에서만 열 수 있어서, 플로팅 서비스가 이 화면을 잠깐 열어요.
 * 결과는 서비스로 넘기고 바로 닫혀요. 앱 화면(MainActivity)은 앞으로 나오지 않아요 (taskAffinity 분리).
 */
class ProjectionConsentActivity : Activity() {

    companion object {
        private const val REQUEST = 1
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null) return // 화면 회전 등으로 다시 만들어지면 이미 묻는 중
        val mpm = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        @Suppress("DEPRECATION")
        startActivityForResult(mpm.createScreenCaptureIntent(), REQUEST)
    }

    @Deprecated("Activity Result API는 androidx가 필요해서 기본 API를 써요")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST) {
            startService(
                Intent(this, FloatingService::class.java)
                    .setAction(FloatingService.ACTION_PROJECTION_RESULT)
                    .putExtra(FloatingService.EXTRA_RESULT_CODE, resultCode)
                    .putExtra(FloatingService.EXTRA_RESULT_DATA, data),
            )
        }
        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }
}
