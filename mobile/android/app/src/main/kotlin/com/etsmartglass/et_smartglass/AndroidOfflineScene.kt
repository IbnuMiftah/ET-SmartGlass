package com.etsmartglass.et_smartglass

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.os.Handler
import android.os.Looper
import androidx.exifinterface.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Handles one local still at a time with the APK's bundled models. */
internal class AndroidOfflineScene(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "et_smartglass/offline_scene")
    private val main = Handler(Looper.getMainLooper())
    private val decoder = Executors.newSingleThreadExecutor()
    private var busy = false
    private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "describe") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val path = call.argument<String>("path")
            when {
                path.isNullOrBlank() -> result.error("image", "A photo is required.", null)
                busy -> result.error("busy", "Offline description is still working.", null)
                else -> {
                    busy = true
                    decoder.execute { decodeAndDescribe(File(path), result) }
                }
            }
        }
    }

    private fun decodeAndDescribe(file: File, result: MethodChannel.Result) {
        val bitmap = try {
            decode(file)
        } catch (_: Exception) {
            main.post { fail(result, "image", "The photo could not be opened. Try a new photo.") }
            return
        }
        main.post {
            if (closed) {
                bitmap.recycle()
            } else {
                describe(bitmap, result)
            }
        }
    }

    private fun describe(bitmap: Bitmap, result: MethodChannel.Result) {
        val image = InputImage.fromBitmap(bitmap, 0)
        val labeler = try {
            ImageLabeling.getClient(
                ImageLabelerOptions.Builder().setConfidenceThreshold(0.65f).build()
            )
        } catch (_: Exception) {
            bitmap.recycle()
            fail(result, "recognition", "Offline description could not run.")
            return
        }
        try {
            labeler.process(image).addOnCompleteListener { task ->
                labeler.close()
                if (closed) {
                    bitmap.recycle()
                    return@addOnCompleteListener
                }
                val labels = if (task.isSuccessful) {
                    task.result.sortedByDescending { it.confidence }.take(3).map { it.text }
                } else {
                    null
                }
                readVisibleText(bitmap, image, labels, result)
            }
        } catch (_: Exception) {
            labeler.close()
            readVisibleText(bitmap, image, null, result)
        }
    }

    private fun readVisibleText(
        bitmap: Bitmap,
        image: InputImage,
        labels: List<String>?,
        result: MethodChannel.Result,
    ) {
        fun finish(text: String?) {
            bitmap.recycle()
            busy = false
            if (closed) return
            if (labels == null && text == null) {
                fail(result, "recognition", "Offline description could not run.")
            } else {
                result.success(mapOf("labels" to labels.orEmpty(), "text" to text.orEmpty()))
            }
        }
        val recognizer = try {
            TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        } catch (_: Exception) {
            finish(null)
            return
        }
        try {
            recognizer.process(image).addOnCompleteListener { task ->
                recognizer.close()
                finish(if (task.isSuccessful) task.result.text.take(480) else null)
            }
        } catch (_: Exception) {
            recognizer.close()
            finish(null)
        }
    }

    private fun fail(result: MethodChannel.Result, code: String, message: String) {
        busy = false
        if (!closed) result.error(code, message, null)
    }

    private fun decode(file: File): Bitmap {
        require(file.isFile && file.length() in 1L..MAX_FILE_BYTES)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        require(bounds.outWidth > 0 && bounds.outHeight > 0 && longest <= MAX_INPUT_EDGE)

        var sample = 1
        while (longest / sample > MAX_DECODED_EDGE) sample *= 2
        val bitmap = requireNotNull(BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }))
        try {
            val orientation = ExifInterface(file).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL,
            )
            val transform = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> transform.setScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> transform.setRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> transform.setScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    transform.setRotate(90f)
                    transform.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_ROTATE_90 -> transform.setRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    transform.setRotate(-90f)
                    transform.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_ROTATE_270 -> transform.setRotate(-90f)
            }
            if (transform.isIdentity) return bitmap
            val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, transform, true)
            if (rotated !== bitmap) bitmap.recycle()
            return rotated
        } catch (error: Exception) {
            bitmap.recycle()
            throw error
        }
    }

    fun close() {
        closed = true
        channel.setMethodCallHandler(null)
        decoder.shutdown()
    }

    private companion object {
        const val MAX_FILE_BYTES = 5L * 1024 * 1024
        const val MAX_INPUT_EDGE = 16384
        const val MAX_DECODED_EDGE = 1024
    }
}
