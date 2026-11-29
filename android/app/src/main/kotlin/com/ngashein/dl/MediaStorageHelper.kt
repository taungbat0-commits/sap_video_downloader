package com.ngashein.dl

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileInputStream

object MediaStorageHelper {

    fun sanitizeFileName(raw: String, ext: String): String {
        val clean = raw.replace(Regex("[\\\\/:*?\"<>|\\r\\n]"), "_")
            .replace(Regex("\\s+"), " ")
            .trim()
            .take(80)
            .ifEmpty { "sap_media_${System.currentTimeMillis()}" }
        val lowerExt = ext.lowercase().trimStart('.')
        return if (clean.lowercase().endsWith(".$lowerExt")) clean else "$clean.$lowerExt"
    }

    fun mimeForExt(ext: String): String {
        return when (ext.lowercase().trimStart('.')) {
            "mp4" -> "video/mp4"
            "webm" -> "video/webm"
            "mov" -> "video/quicktime"
            "mkv" -> "video/x-matroska"
            "mp3" -> "audio/mpeg"
            "m4a" -> "audio/mp4"
            "aac" -> "audio/aac"
            "wav" -> "audio/wav"
            else -> "application/octet-stream"
        }
    }

    fun saveToPublicStorage(
        context: Context,
        sourceFile: File,
        desiredName: String,
        ext: String,
        isAudio: Boolean
    ): Map<String, Any> {
        val safeName = sanitizeFileName(desiredName, ext)
        val mime = mimeForExt(ext)
        val size = sourceFile.length()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = context.contentResolver
            val collection = if (isAudio) {
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            } else {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            }
            val relPath = if (isAudio) {
                "${Environment.DIRECTORY_MUSIC}/Downloader"
            } else {
                "${Environment.DIRECTORY_MOVIES}/Downloader"
            }

            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relPath)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val uri = resolver.insert(collection, values)
                ?: throw IllegalStateException("Failed to create MediaStore entry")

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(sourceFile).use { input ->
                        input.copyTo(out)
                    }
                } ?: throw IllegalStateException("Failed to open output stream")

                val done = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                resolver.update(uri, done, null, null)
            } catch (e: Throwable) {
                resolver.delete(uri, null, null)
                throw e
            } finally {
                sourceFile.delete()
            }

            return mapOf(
                "uri" to uri.toString(),
                "displayPath" to "$relPath/$safeName",
                "fileName" to safeName,
                "fileSize" to size
            )
        } else {
            @Suppress("DEPRECATION")
            val moviesDir = Environment.getExternalStoragePublicDirectory(
                Environment.DIRECTORY_MOVIES
            )
            val targetDir = File(moviesDir, "Downloader").apply { mkdirs() }
            var targetFile = File(targetDir, safeName)
            var counter = 1
            val baseName = safeName.substringBeforeLast('.')
            val fileExt = safeName.substringAfterLast('.', ext)
            while (targetFile.exists()) {
                targetFile = File(targetDir, "${baseName}_$counter.$fileExt")
                counter++
            }

            sourceFile.copyTo(targetFile, overwrite = true)
            sourceFile.delete()

            MediaScannerConnection.scanFile(
                context,
                arrayOf(targetFile.absolutePath),
                arrayOf(mime),
                null
            )

            return mapOf(
                "uri" to targetFile.absolutePath,
                "displayPath" to "Movies/Downloader/${targetFile.name}",
                "fileName" to targetFile.name,
                "fileSize" to targetFile.length()
            )
        }
    }

    fun openFile(context: Context, uriOrPath: String, mimeType: String): Boolean {
        return try {
            val uri = resolveShareableUri(context, uriOrPath) ?: return false
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeType)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun shareFile(context: Context, uriOrPath: String, mimeType: String, title: String): Boolean {
        return try {
            val uri = resolveShareableUri(context, uriOrPath) ?: return false
            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_SUBJECT, title)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(shareIntent, "Share media").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
            true
        } catch (_: Throwable) {
            false
        }
    }

    fun deleteFile(context: Context, uriOrPath: String): Boolean {
        return try {
            if (uriOrPath.startsWith("content://")) {
                context.contentResolver.delete(Uri.parse(uriOrPath), null, null) > 0
            } else {
                val f = File(uriOrPath)
                !f.exists() || f.delete()
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun resolveShareableUri(context: Context, uriOrPath: String): Uri? {
        if (uriOrPath.startsWith("content://")) {
            return Uri.parse(uriOrPath)
        }
        val file = File(uriOrPath)
        if (!file.exists()) return null
        return FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file
        )
    }
}
