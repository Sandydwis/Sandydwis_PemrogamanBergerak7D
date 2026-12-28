
package id.ac.moneybook.moneybook_personal

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import android.os.Build
import java.io.File
import java.io.IOException

internal object ReceiptPhoto {

    private const val maxSide = 3200
    private const val enhancedSide = 2200
    private const val columnSide = 2500

    fun normalize(path: String, cacheDir: File): String {
        val source = File(path)

        val bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            ImageDecoder.decodeBitmap(
                ImageDecoder.createSource(source)
            ) { decoder, info, _ ->

                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE

                val largest = maxOf(
                    info.size.width,
                    info.size.height
                )

                if (largest > maxSide) {
                    decoder.setTargetSize(
                        (info.size.width.toLong() * maxSide / largest)
                            .toInt().coerceAtLeast(1),
                        (info.size.height.toLong() * maxSide / largest)
                            .toInt().coerceAtLeast(1),
                    )
                }
            }
        } else {
            decodeLegacy(source)
        }

        return writeJpeg(bitmap, cacheDir)
    }

    // Memperbesar foto kecil dan meningkatkan kontras.
    fun enhance(path: String, cacheDir: File): String {
        val bitmap = BitmapFactory.decodeFile(path)
            ?: throw IOException("JPEG decoding failed")

        try {
            val filtered = filterForOcr(
                bitmap,
                enhancedSide,
                1.32f,
                -31f
            )

            return writeJpeg(filtered, cacheDir)
        } finally {
            bitmap.recycle()
        }
    }

    // Memotong bagian kanan nota berdasarkan
    // posisi judul kolom JUMLAH dari OCR.
    fun cropAmounts(
        path: String,
        cacheDir: File,
        left: Int,
        top: Int
    ): String {
        val bitmap = BitmapFactory.decodeFile(path)
            ?: throw IOException("JPEG decoding failed")

        try {
            val x = left.coerceIn(
                0,
                bitmap.width - 1
            )

            val y = top.coerceIn(
                0,
                bitmap.height - 1
            )

            val width = bitmap.width - x
            val height = bitmap.height - y

            if (width < 16 || height < 16) {
                throw IOException("Invalid receipt crop")
            }

            val cropped = Bitmap.createBitmap(
                bitmap,
                x,
                y,
                width,
                height
            )

            try {
                val enhanced = filterForOcr(
                    cropped,
                    columnSide,
                    1.45f,
                    -42f
                )

                return writeJpeg(enhanced, cacheDir)
            } finally {
                if (cropped !== bitmap) {
                    cropped.recycle()
                }
            }

        } finally {
            bitmap.recycle()
        }
    }

    // Membuat gambar grayscale dengan pembesaran
    // dan kontras untuk pembacaan OCR.
    private fun filterForOcr(
        source: Bitmap,
        targetSide: Int,
        contrastValue: Float,
        brightness: Float
    ): Bitmap {

        val largest = maxOf(
            source.width,
            source.height
        )

        val target = maxOf(
            largest,
            targetSide
        ).coerceAtMost(maxSide)

        val scale = target.toFloat() / largest.toFloat()

        val width = (source.width * scale)
            .toInt()
            .coerceAtLeast(1)

        val height = (source.height * scale)
            .toInt()
            .coerceAtLeast(1)

        val filtered = Bitmap.createBitmap(
            width,
            height,
            Bitmap.Config.ARGB_8888
        )

        val grayscale = ColorMatrix().apply {
            setSaturation(0f)
        }

        val contrast = ColorMatrix(
            floatArrayOf(
                contrastValue, 0f, 0f, 0f, brightness,
                0f, contrastValue, 0f, 0f, brightness,
                0f, 0f, contrastValue, 0f, brightness,
                0f, 0f, 0f, 1f, 0f
            )
        ).apply {
            preConcat(grayscale)
        }

        val paint = Paint(
            Paint.ANTI_ALIAS_FLAG or
                    Paint.FILTER_BITMAP_FLAG
        ).apply {
            colorFilter = ColorMatrixColorFilter(
                contrast
            )
        }

        Canvas(filtered).drawBitmap(
            source,
            null,
            Rect(0, 0, width, height),
            paint
        )

        return filtered
    }

    private fun writeJpeg(
        bitmap: Bitmap,
        cacheDir: File
    ): String {

        var destination: File? = null

        try {
            val jpeg = File.createTempFile(
                "receipt-",
                ".jpg",
                cacheDir
            )

            destination = jpeg

            jpeg.outputStream().use {
                if (!bitmap.compress(
                        Bitmap.CompressFormat.JPEG,
                        96,
                        it
                    )
                ) {
                    throw IOException(
                        "JPEG encoding failed"
                    )
                }
            }

            return jpeg.absolutePath

        } catch (error: Exception) {
            destination?.delete()
            throw error

        } finally {
            bitmap.recycle()
        }
    }

    private fun decodeLegacy(source: File): Bitmap {

        val bounds = BitmapFactory.Options().apply {
            inJustDecodeBounds = true
        }

        BitmapFactory.decodeFile(
            source.path,
            bounds
        )

        var sample = 1

        while (
            maxOf(
                bounds.outWidth,
                bounds.outHeight
            ) / sample > maxSide
        ) {
            sample *= 2
        }

        val options = BitmapFactory.Options().apply {
            inSampleSize = sample
        }

        val bitmap = BitmapFactory.decodeFile(
            source.path,
            options
        ) ?: throw IOException("Image decoding failed")

        val orientation = try {
            ExifInterface(
                source.path
            ).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (error: IOException) {
            ExifInterface.ORIENTATION_NORMAL
        }

        val matrix = Matrix().apply {

            when (orientation) {

                ExifInterface.ORIENTATION_FLIP_HORIZONTAL ->
                    setScale(-1f, 1f)

                ExifInterface.ORIENTATION_ROTATE_180 ->
                    setRotate(180f)

                ExifInterface.ORIENTATION_FLIP_VERTICAL ->
                    setScale(1f, -1f)

                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    setRotate(90f)
                    postScale(-1f, 1f)
                }

                ExifInterface.ORIENTATION_ROTATE_90 ->
                    setRotate(90f)

                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    setRotate(-90f)
                    postScale(-1f, 1f)
                }

                ExifInterface.ORIENTATION_ROTATE_270 ->
                    setRotate(-90f)
            }
        }

        if (matrix.isIdentity) {
            return bitmap
        }

        return Bitmap.createBitmap(
            bitmap,
            0,
            0,
            bitmap.width,
            bitmap.height,
            matrix,
            true
        ).also {
            if (it !== bitmap) {
                bitmap.recycle()
            }
        }
    }
}
