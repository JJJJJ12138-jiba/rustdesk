package com.carriez.flutter_hbb

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.Proxy
import java.net.URL
import kotlin.concurrent.thread

class PhotoFileProvider : FileProvider()

internal class PhotoUploadHelper(private val activity: Activity) {
    private companion object {
        const val REQUEST_PHOTO = 401
        const val REQUEST_GALLERY = 402
        const val MAX_EDGE = 2048
        const val TAG = "PhotoUpload"
        const val URI_FLAGS = Intent.FLAG_GRANT_READ_URI_PERMISSION or
            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        val HOST = Regex("[a-zA-Z0-9.-]{1,253}")
    }

    private data class Capture(val file: File, val host: String, val result: MethodChannel.Result)
    private data class Gallery(val host: String, val result: MethodChannel.Result)

    private lateinit var channel: MethodChannel
    private var capture: Capture? = null
    private var gallery: Gallery? = null
    private var uploading = false

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "com.rusttable.remote/photo")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeAndUpload", "captureAndUpload" -> takePhoto(call.argument<String>("targetHost"), result)
                "pickAndUpload" -> pickPhotos(call.argument<String>("targetHost"), result)
                else -> result.notImplemented()
            }
        }
    }

    private fun takePhoto(host: String?, result: MethodChannel.Result) {
        if (host == null || !HOST.matches(host)) {
            result.success(failure("invalid_host"))
            return
        }
        if (capture != null || gallery != null || uploading) {
            result.success(failure("busy"))
            return
        }
        try {
            val dir = File(activity.cacheDir, "photo_upload")
            if (!dir.isDirectory && !dir.mkdirs()) throw IOException("Could not create photo cache")
            val file = File.createTempFile("capture-", ".jpg", dir)
            capture = Capture(file, host, result)
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.fileprovider", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("Photo", uri)
                addFlags(URI_FLAGS)
            }
            activity.startActivityForResult(intent, REQUEST_PHOTO)
        } catch (e: Exception) {
            Log.w(TAG, "Could not open the camera", e)
            capture?.let { deletePhoto(it.file) }
            capture = null
            result.success(failure("camera_unavailable"))
        }
    }

    private fun pickPhotos(host: String?, result: MethodChannel.Result) {
        if (host == null || !HOST.matches(host)) {
            result.success(gallerySummary(0, 0, false, "invalid_host"))
            return
        }
        if (capture != null || gallery != null || uploading) {
            result.success(gallerySummary(0, 0, false, "busy"))
            return
        }
        try {
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "image/*"
                addCategory(Intent.CATEGORY_OPENABLE)
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
            gallery = Gallery(host, result)
            activity.startActivityForResult(Intent.createChooser(intent, null), REQUEST_GALLERY)
        } catch (e: Exception) {
            Log.w(TAG, "Could not open the image picker", e)
            gallery = null
            result.success(gallerySummary(0, 0, false, "gallery_unavailable"))
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQUEST_GALLERY) {
            onGalleryResult(resultCode, data)
            return true
        }
        if (requestCode != REQUEST_PHOTO) return false
        val photo = capture ?: return true
        capture = null
        if (resultCode != Activity.RESULT_OK) {
            deletePhoto(photo.file)
            photo.result.success(failure("cancelled"))
            return true
        }

        uploading = true
        channel.invokeMethod("uploadStarted", null)
        thread(name = "photo-upload") {
            val result = try {
                upload(photo.host, encodeJpeg(photo.file))
            } catch (e: Exception) {
                Log.w(TAG, "Could not prepare the photo", e)
                failure("invalid_photo")
            } finally {
                deletePhoto(photo.file)
            }
            activity.runOnUiThread {
                uploading = false
                photo.result.success(result)
            }
        }
        return true
    }

    private fun onGalleryResult(resultCode: Int, data: Intent?) {
        val selection = gallery ?: return
        gallery = null
        if (resultCode != Activity.RESULT_OK) {
            selection.result.success(mapOf("ok" to false, "cancelled" to true))
            return
        }

        val images = linkedSetOf<Uri>()
        data?.clipData?.let { items ->
            for (index in 0 until items.itemCount) {
                items.getItemAt(index).uri?.let { images.add(it) }
            }
        }
        data?.data?.let { images.add(it) }
        if (images.isEmpty()) {
            selection.result.success(gallerySummary(0, 0, false, "invalid_photo"))
            return
        }

        uploading = true
        channel.invokeMethod("uploadStarted", null)
        thread(name = "gallery-upload") {
            var uploaded = 0
            var clipboard = false
            var error: String? = null
            for (uri in images) {
                val result = try {
                    upload(selection.host, encodeGalleryJpeg(uri))
                } catch (e: Exception) {
                    Log.w(TAG, "Could not prepare a gallery image", e)
                    failure("invalid_photo")
                }
                if (result["ok"] == true) {
                    uploaded++
                    clipboard = result["clipboard"] == true
                } else if (error == null) {
                    error = result["error"] as? String
                }
            }
            val summary = gallerySummary(uploaded, images.size, clipboard, error)
            activity.runOnUiThread {
                uploading = false
                selection.result.success(summary)
            }
        }
    }

    private fun gallerySummary(uploaded: Int, total: Int, clipboard: Boolean, error: String?) =
        mapOf(
            "ok" to (total > 0 && uploaded == total),
            "uploaded" to uploaded,
            "failed" to (total - uploaded),
            "total" to total,
            "clipboard" to clipboard,
            "error" to error,
        )

    private fun deletePhoto(file: File) {
        if (!file.delete() && file.exists()) Log.w(TAG, "Could not remove cached photo")
    }

    private fun encodeJpeg(file: File): ByteArray = encodeJpeg(
        { BitmapFactory.decodeFile(file.path, it) },
        { ExifInterface(file.path).orientation() },
    )

    private fun encodeGalleryJpeg(uri: Uri): ByteArray = encodeJpeg(
        { options ->
            activity.contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, options)
            }
        },
        {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                try {
                    activity.contentResolver.openInputStream(uri)?.use {
                        ExifInterface(it).orientation()
                    } ?: ExifInterface.ORIENTATION_NORMAL
                } catch (e: IOException) {
                    Log.v(TAG, "EXIF orientation unavailable for gallery image", e)
                    ExifInterface.ORIENTATION_NORMAL
                }
            } else {
                ExifInterface.ORIENTATION_NORMAL
            }
        },
    )

    private fun encodeJpeg(
        decode: (BitmapFactory.Options) -> Bitmap?,
        readOrientation: () -> Int,
    ): ByteArray {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        decode(bounds)
        val edge = maxOf(bounds.outWidth, bounds.outHeight)
        if (edge <= 0) throw IOException("Invalid photo dimensions")

        val options = BitmapFactory.Options().apply { inSampleSize = 1 }
        while (edge / options.inSampleSize >= MAX_EDGE * 2) {
            options.inSampleSize *= 2
        }
        val bitmap = decode(options) ?: throw IOException("Could not decode photo")
        try {
            val matrix = orientationMatrix(readOrientation())
            val scale = minOf(1f, MAX_EDGE.toFloat() / maxOf(bitmap.width, bitmap.height))
            matrix.postScale(scale, scale)
            val resized = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            try {
                val output = ByteArrayOutputStream()
                if (!resized.compress(Bitmap.CompressFormat.JPEG, 88, output)) {
                    throw IOException("Could not encode photo")
                }
                return output.toByteArray()
            } finally {
                if (resized !== bitmap) resized.recycle()
            }
        } finally {
            bitmap.recycle()
        }
    }

    private fun ExifInterface.orientation(): Int =
        getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)

    private fun orientationMatrix(orientation: Int): Matrix = Matrix().apply {
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                setRotate(90f)
                postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                setRotate(-90f)
                postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(-90f)
        }
    }

    private fun upload(host: String, bytes: ByteArray): Map<String, Any?> {
        return try {
            val connection = URL("http", host, 18923, "/upload")
                .openConnection(Proxy.NO_PROXY) as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 5_000
                connection.readTimeout = 20_000
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "image/jpeg")
                connection.setFixedLengthStreamingMode(bytes.size)
                connection.outputStream.use { it.write(bytes) }
                if (connection.responseCode !in 200..299) return failure("receiver_rejected")
                val response = connection.inputStream.bufferedReader(Charsets.UTF_8).use {
                    val buffer = CharArray(4096)
                    var length = 0
                    while (length < buffer.size) {
                        val next = it.read(buffer, length, buffer.size - length)
                        if (next < 0) break
                        length += next
                    }
                    JSONObject(String(buffer, 0, length))
                }
                if (!response.optBoolean("ok")) return failure("receiver_rejected")
                mapOf("ok" to true, "clipboard" to response.optBoolean("clipboard"),
                    "bytes" to bytes.size, "error" to null)
            } finally {
                connection.disconnect()
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not send the photo to the PC receiver", e)
            failure("upload_failed")
        }
    }

    private fun failure(error: String): Map<String, Any?> =
        mapOf("ok" to false, "clipboard" to false, "bytes" to 0, "error" to error)
}
