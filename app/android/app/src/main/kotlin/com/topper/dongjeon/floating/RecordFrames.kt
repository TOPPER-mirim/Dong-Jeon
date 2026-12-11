package com.topper.dongjeon.floating

import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * 녹화 영상에서 장면 후보를 꺼내고, 고른 장면을 이미지로 만들어요 (T30).
 *
 * 장면 고르기 자체는 Dart(`lib/floating/frame_select.dart`)가 해요. 여기서는
 * 1. [readCandidates]: 영상을 처음부터 한 번 풀면서 [everyUs]마다 밝기(Y)만 가로 [smallWidth]로 줄여 모으고
 * 2. [extractFrames]: 고른 시각의 원본 프레임을 PNG로 만들어요.
 * 기준 구현: `data/scripts/video_frames.py` (`read_candidates`, `to_small`)
 */
object RecordFrames {

    class Candidates(
        val timesUs: LongArray,
        val width: Int,
        val height: Int,
        /** 후보마다 width × height 바이트를 이어 붙인 흑백 */
        val pixels: ByteArray,
    )

    private const val TIMEOUT_US = 10_000L

    fun readCandidates(file: File, everyUs: Long, smallWidth: Int): Candidates {
        val extractor = MediaExtractor()
        extractor.setDataSource(file.absolutePath)
        val track = (0 until extractor.trackCount).firstOrNull {
            extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
        } ?: run {
            extractor.release()
            error("영상 트랙이 없어요")
        }
        extractor.selectTrack(track)
        val format = extractor.getTrackFormat(track)
        val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
        val times = ArrayList<Long>()
        val out = ByteArrayOutputStream()
        var smallH = 0
        // getOutputImage로 Y 평면을 읽을 수 있는 형식으로 받아요
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var nextUs = 0L
            var idleAfterInput = 0
            while (true) {
                if (!inputDone) {
                    val inIndex = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (inIndex >= 0) {
                        val buf = codec.getInputBuffer(inIndex)!!
                        val size = extractor.readSampleData(buf, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val outIndex = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                if (outIndex < 0) {
                    // 끝 표시가 오지 않는 디코더 대비: 입력을 다 넣고 3초 동안 나오는 게 없으면 멈춰요
                    if (inputDone && ++idleAfterInput > 300) break
                    continue
                }
                idleAfterInput = 0
                val end = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                if (info.size > 0 && info.presentationTimeUs >= nextUs) {
                    codec.getOutputImage(outIndex)?.use { image ->
                        val plane = image.planes[0] // Y = 밝기 (흑백)
                        val crop = image.cropRect
                        val small = shrinkLuma(
                            plane.buffer, plane.rowStride, plane.pixelStride,
                            crop.left, crop.top, crop.width(), crop.height(), smallWidth,
                        )
                        smallH = small.size / smallWidth
                        out.write(small)
                        times.add(info.presentationTimeUs)
                        // 프레임 간격이 일정하지 않아도 everyUs마다 하나
                        while (nextUs <= info.presentationTimeUs) nextUs += everyUs
                    }
                }
                codec.releaseOutputBuffer(outIndex, false)
                if (end) break
            }
        } finally {
            runCatching { codec.stop() }
            codec.release()
            extractor.release()
        }
        return Candidates(times.toLongArray(), smallWidth, smallH, out.toByteArray())
    }

    /** 밝기 평면을 가로 [dstW]로 줄여요 (비율 유지, 칸마다 평균 = OpenCV INTER_AREA와 비슷) */
    private fun shrinkLuma(
        buf: java.nio.ByteBuffer, rowStride: Int, pixelStride: Int,
        left: Int, top: Int, w: Int, h: Int, dstW: Int,
    ): ByteArray {
        val dstH = maxOf(8, Math.round(h.toDouble() * dstW / w).toInt())
        val dst = ByteArray(dstW * dstH)
        val sums = LongArray(dstW)
        val counts = IntArray(dstW)
        val xMap = IntArray(w) { minOf(dstW - 1, it * dstW / w) }
        var dy = 0
        for (y in 0..h) {
            val ty = if (y == h) dstH else minOf(dstH - 1, y * dstH / h)
            if (ty != dy) {
                // 한 줄 완성
                for (x in 0 until dstW) {
                    dst[dy * dstW + x] = (if (counts[x] == 0) 255 else (sums[x] / counts[x]).toInt()).toByte()
                }
                sums.fill(0)
                counts.fill(0)
                dy = ty
                if (y == h) break
            }
            val rowStart = (top + y) * rowStride + left * pixelStride
            for (x in 0 until w) {
                val tx = xMap[x]
                sums[tx] += (buf.get(rowStart + x * pixelStride).toInt() and 0xff).toLong()
                counts[tx]++
            }
        }
        return dst
    }

    /** 고른 시각의 프레임을 원본 크기 PNG로 */
    fun extractFrames(file: File, timesUs: List<Long>): List<ByteArray> {
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(file.absolutePath)
            return timesUs.map { t ->
                val bmp = r.getFrameAtTime(t, MediaMetadataRetriever.OPTION_CLOSEST)
                    ?: error("프레임을 꺼내지 못했어요 ($t)")
                try {
                    ByteArrayOutputStream().also { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
                } finally {
                    bmp.recycle()
                }
            }
        } finally {
            r.release()
        }
    }
}
