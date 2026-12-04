package com.example.social_media_downloader

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "media_saver/downloads"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveToDownloads") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                try {
                    val name = call.argument<String>("name") ?: "downloaded_media"
                    val mime = call.argument<String>("mime") ?: "application/octet-stream"
                    val bytes = call.argument<ByteArray>("bytes")
                        ?: throw IllegalArgumentException("Missing file data")

                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        throw IllegalStateException("Android 10 or newer is required.")
                    }

                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                        put(MediaStore.MediaColumns.MIME_TYPE, mime)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/MediaSaver")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }

                    val resolver = applicationContext.contentResolver
                    val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                    val item = resolver.insert(collection, values)
                        ?: throw IllegalStateException("Could not create download entry")

                    try {
                        resolver.openOutputStream(item)?.use { stream ->
                            stream.write(bytes)
                            stream.flush()
                        } ?: throw IllegalStateException("Could not open output file")

                        val complete = ContentValues().apply {
                            put(MediaStore.MediaColumns.IS_PENDING, 0)
                        }
                        resolver.update(item, complete, null, null)
                        result.success(item.toString())
                    } catch (e: Exception) {
                        resolver.delete(item, null, null)
                        throw e
                    }
                } catch (e: Exception) {
                    result.error("SAVE_FAILED", e.message ?: "Unable to save file", null)
                }
            }
    }
}
