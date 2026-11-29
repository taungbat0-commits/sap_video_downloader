package com.ngashein.dl

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.yausername.aria2c.Aria2c
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class YtDlpBridge(private val appContext: Context) : EventChannel.StreamHandler {
    companion object {
        const val CHANNEL = "com.ngashein.dl/ytdlp"
        const val PROGRESS_CHANNEL = "com.ngashein.dl/ytdlp_progress"
    }

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var isInitialized = false

    @Volatile
    private var ffmpegReady = false

    @Volatile
    private var aria2cReady = false

    @Volatile
    private var progressSink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        progressSink = events
    }

    override fun onCancel(arguments: Any?) {
        progressSink = null
    }

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "initEngine" -> initEngine(result)
            "updateYtDlp" -> {
                val channel = call.argument<String>("channel") ?: "nightly"
                updateYtDlp(channel, result)
            }
            "extractInfo" -> {
                val url = call.argument<String>("url")
                val processId = call.argument<String>("processId") ?: "extract_info"
                if (url.isNullOrBlank()) {
                    result.error("INVALID_URL", "URL is required", null)
                } else {
                    extractInfo(url, processId, result)
                }
            }
            "downloadMedia" -> {
                val url = call.argument<String>("url") ?: ""
                val formatSelector = call.argument<String>("formatSelector") ?: ""
                val title = call.argument<String>("title") ?: "video"
                val ext = call.argument<String>("ext") ?: "mp4"
                val isAudioOnly = call.argument<Boolean>("isAudioOnly") ?: false
                val useAria2c = call.argument<Boolean>("useAria2c") ?: true
                val processId = call.argument<String>("processId") ?: "dl_${System.currentTimeMillis()}"
                if (url.isBlank()) {
                    result.error("INVALID_URL", "URL is required", null)
                } else {
                    downloadMedia(url, formatSelector, title, ext, isAudioOnly, useAria2c, processId, result)
                }
            }
            "saveToPublicStorage" -> {
                val sourcePath = call.argument<String>("sourcePath") ?: ""
                val title = call.argument<String>("title") ?: "media"
                val ext = call.argument<String>("ext") ?: "mp4"
                val isAudio = call.argument<Boolean>("isAudio") ?: false
                saveToPublicStorage(sourcePath, title, ext, isAudio, result)
            }
            "getSdkInt" -> {
                result.success(Build.VERSION.SDK_INT)
            }
            "getTempDir" -> {
                val dir = File(appContext.cacheDir, "sap_downloads").apply { mkdirs() }
                result.success(dir.absolutePath)
            }
            "openFile" -> {
                val uri = call.argument<String>("uri") ?: ""
                val ext = call.argument<String>("ext") ?: "mp4"
                val ok = MediaStorageHelper.openFile(appContext, uri, MediaStorageHelper.mimeForExt(ext))
                result.success(ok)
            }
            "shareFile" -> {
                val uri = call.argument<String>("uri") ?: ""
                val ext = call.argument<String>("ext") ?: "mp4"
                val title = call.argument<String>("title") ?: "Media"
                val ok = MediaStorageHelper.shareFile(appContext, uri, MediaStorageHelper.mimeForExt(ext), title)
                result.success(ok)
            }
            "deleteFile" -> {
                val uri = call.argument<String>("uri") ?: ""
                val ok = MediaStorageHelper.deleteFile(appContext, uri)
                result.success(ok)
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
            aria2cReady = try {
                Aria2c.getInstance().init(appContext)
                true
            } catch (_: Throwable) {
                false
            }
            isInitialized = true
        }
    }

    private fun readYtDlpVersion(): String {
        val req = YoutubeDLRequest(emptyList()).apply {
            addOption("--version")
        }
        return YoutubeDL.getInstance().execute(req).out.trim()
    }

    private fun initEngine(result: MethodChannel.Result) {
        executor.execute {
            try {
                ensureInitialized()
                val ver = readYtDlpVersion()
                postSuccess(
                    result,
                    mapOf(
                        "initialized" to true,
                        "ffmpegReady" to ffmpegReady,
                        "aria2cReady" to aria2cReady,
                        "version" to ver
                    )
                )
            } catch (e: Throwable) {
                postError(
                    result,
                    "INIT_FAILED",
                    "${e.javaClass.simpleName}: ${e.message ?: "Failed to initialize yt-dlp"}"
                )
            }
        }
    }

    private fun updateYtDlp(channel: String, result: MethodChannel.Result) {
        executor.execute {
            try {
                ensureInitialized()
                val normalized = channel.lowercase()
                val updateChannel = if (normalized == "stable") {
                    YoutubeDL.UpdateChannel.STABLE
                } else {
                    YoutubeDL.UpdateChannel.NIGHTLY
                }
                val status = YoutubeDL.getInstance().updateYoutubeDL(appContext, updateChannel)
                val ver = readYtDlpVersion()
                postSuccess(
                    result,
                    mapOf(
                        "status" to (status?.name ?: "FAILED"),
                        "version" to ver,
                        "channel" to normalized
                    )
                )
            } catch (e: Throwable) {
                postError(
                    result,
                    "UPDATE_FAILED",
                    "${e.javaClass.simpleName}: ${e.message ?: "Failed to update yt-dlp"}"
                )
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
                    addOption("--force-ipv4")
                    addOption("--socket-timeout", "20")
                    addOption("--skip-download")
                }
                val response = YoutubeDL.getInstance().execute(req, processId, null)
                postSuccess(result, response.out)
            } catch (e: Throwable) {
                postError(
                    result,
                    "EXTRACT_FAILED",
                    "${e.javaClass.simpleName}: ${e.message ?: "yt-dlp extraction failed"}"
                )
            }
        }
    }

    private fun downloadMedia(
        url: String,
        formatSelector: String,
        title: String,
        ext: String,
        isAudioOnly: Boolean,
        useAria2c: Boolean,
        processId: String,
        result: MethodChannel.Result
    ) {
        executor.execute {
            val workDir = File(appContext.cacheDir, "ytdlp_work/$processId").apply { mkdirs() }
            try {
                ensureInitialized()
                val outTemplate = File(workDir, "media.%(ext)s").absolutePath
                val req = YoutubeDLRequest(url).apply {
                    addOption("--no-playlist")
                    addOption("--no-warnings")
                    addOption("--newline")
                    addOption("--force-ipv4")
                    addOption("--no-mtime")
                    addOption("--retries", "3")
                    addOption("--fragment-retries", "3")
                    addOption("--socket-timeout", "20")
                    addOption("--concurrent-fragments", "4")
                    addOption("-o", outTemplate)

                    if (useAria2c && aria2cReady) {
                        addOption("--downloader", "libaria2c.so")
                        addOption("--downloader", "dash,m3u8:native")
                        addOption(
                            "--downloader-args",
                            "aria2c:--summary-interval=1 -x 8 -s 8 -k 1M --file-allocation=none"
                        )
                    }

                    if (formatSelector.isNotBlank()) {
                        addOption("-f", formatSelector)
                    }
                    if (isAudioOnly) {
                        addOption("-x")
                        addOption("--audio-format", "mp3")
                        addOption("--audio-quality", "0")
                    } else {
                        addOption("--merge-output-format", "mp4")
                    }
                }

                YoutubeDL.getInstance().execute(req, processId) { progress, etaInSeconds, line ->
                    mainHandler.post {
                        progressSink?.success(
                            mapOf(
                                "processId" to processId,
                                "progress" to progress.toDouble(),
                                "eta" to etaInSeconds,
                                "line" to line
                            )
                        )
                    }
                }

                val outputFile = workDir.listFiles()
                    ?.filter {
                        it.isFile &&
                            !it.name.endsWith(".part") &&
                            !it.name.endsWith(".ytdl") &&
                            !it.name.endsWith(".aria2")
                    }
                    ?.maxByOrNull { it.length() }
                    ?: throw IllegalStateException("Download completed but output file was not found")

                val finalExt = outputFile.extension.ifBlank { ext }
                val saved = MediaStorageHelper.saveToPublicStorage(
                    context = appContext,
                    sourceFile = outputFile,
                    desiredName = title,
                    ext = finalExt,
                    isAudio = isAudioOnly
                )
                postSuccess(result, saved)
            } catch (e: Throwable) {
                postError(
                    result,
                    "DOWNLOAD_FAILED",
                    "${e.javaClass.simpleName}: ${e.message ?: "Download failed"}"
                )
            } finally {
                workDir.deleteRecursively()
            }
        }
    }

    private fun saveToPublicStorage(
        sourcePath: String,
        title: String,
        ext: String,
        isAudio: Boolean,
        result: MethodChannel.Result
    ) {
        executor.execute {
            try {
                val src = File(sourcePath)
                if (!src.exists()) {
                    postError(result, "FILE_NOT_FOUND", "Temporary download file missing")
                    return@execute
                }
                val saved = MediaStorageHelper.saveToPublicStorage(
                    context = appContext,
                    sourceFile = src,
                    desiredName = title,
                    ext = ext,
                    isAudio = isAudio
                )
                postSuccess(result, saved)
            } catch (e: Throwable) {
                postError(result, "SAVE_FAILED", e.message ?: "Failed to save file")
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
        progressSink = null
        executor.shutdown()
    }
}
