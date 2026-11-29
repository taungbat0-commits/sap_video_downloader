package com.ngashein.dl

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class YtDlpBridge(private val appContext: Context) {
    companion object {
        const val CHANNEL = "com.ngashein.dl/ytdlp"
    }

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isInitialized = false

    @Volatile
    private var ffmpegReady = false

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initEngine" -> initEngine(result)
            "extractInfo" -> {
                val url = call.argument<String>("url")
                val processId = call.argument<String>("processId") ?: "extract_info"
                if (url.isNullOrBlank()) {
                    result.error("INVALID_URL", "URL is required", null)
                } else {
                    extractInfo(url, processId, result)
                }
            }
            "cancelProcess" -> {
                val processId = call.argument<String>("processId") ?: ""
                val cancelled = if (processId.isNotEmpty()) {
                    YoutubeDL.getInstance().destroyProcessById(processId)
                } else {
                    false
                }
                result.success(cancelled)
            }
            else -> result.notImplemented()
        }
    }

    private fun ensureInitialized() {
        if (isInitialized) return
        synchronized(this) {
            if (isInitialized) return
            YoutubeDL.getInstance().init(appContext)
            ffmpegReady = try {
                FFmpeg.getInstance().init(appContext)
                true
            } catch (_: Throwable) {
                false
            }
            isInitialized = true
        }
    }

    private fun initEngine(result: MethodChannel.Result) {
        executor.execute {
            try {
                ensureInitialized()
                val req = YoutubeDLRequest(emptyList()).apply {
                    addOption("--version")
                }
                val ver = YoutubeDL.getInstance().execute(req).out.trim()
                postSuccess(
                    result,
                    mapOf(
                        "initialized" to true,
                        "ffmpegReady" to ffmpegReady,
                        "version" to ver
                    )
                )
            } catch (e: Throwable) {
                postError(result, "INIT_FAILED", e.message ?: "Failed to initialize yt-dlp")
            }
        }
    }

    private fun extractInfo(url: String, processId: String, result: MethodChannel.Result) {
        executor.execute {
            try {
                ensureInitialized()
                val req = YoutubeDLRequest(url).apply {
                    addOption("--dump-single-json")
                    addOption("--no-playlist")
                    addOption("--no-warnings")
                    addOption("--skip-download")
                }
                val response = YoutubeDL.getInstance().execute(req, processId, null)
                postSuccess(result, response.out)
            } catch (e: Throwable) {
                postError(result, "EXTRACT_FAILED", e.message ?: "yt-dlp extraction failed")
            }
        }
    }

    private fun postSuccess(result: MethodChannel.Result, data: Any?) {
        mainHandler.post { result.success(data) }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post { result.error(code, message, null) }
    }

    fun dispose() {
        executor.shutdown()
    }
}
