
package id.ac.moneybook.moneybook_personal

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.DocumentsContract
import android.provider.Settings
import java.io.IOException
import java.io.OutputStream
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private data class PendingExport(
        val write: (OutputStream) -> Unit,
        val result: MethodChannel.Result,
    )

    private var pendingExport: PendingExport? = null
    private val exportRequestCode = 2854

    override fun configureFlutterEngine(
        flutterEngine: FlutterEngine
    ) {

        super.configureFlutterEngine(flutterEngine)

        val messenger =
            flutterEngine.dartExecutor.binaryMessenger

        // Pemrosesan foto nota.
        MethodChannel(
            messenger,
            "moneybook/receipt_photo",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "normalize", "enhance", "cropAmounts" -> {

                    try {

                        val path = requireNotNull(
                            call.argument<String>("path")
                        )

                        val processed = when (call.method) {

                            "enhance" -> {
                                ReceiptPhoto.enhance(
                                    path,
                                    cacheDir
                                )
                            }

                            "cropAmounts" -> {

                                val left = requireNotNull(
                                    call.argument<Int>("left")
                                )

                                val top = requireNotNull(
                                    call.argument<Int>("top")
                                )

                                ReceiptPhoto.cropAmounts(
                                    path,
                                    cacheDir,
                                    left,
                                    top
                                )
                            }

                            else -> {
                                ReceiptPhoto.normalize(
                                    path,
                                    cacheDir
                                )
                            }
                        }

                        result.success(processed)

                    } catch (error: Exception) {

                        result.error(
                            "unreadable_photo",
                            "Foto tidak dapat dibuka.",
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }

        // Fitur ekspor laporan.
        MethodChannel(
            messenger,
            "moneybook/report_export"
        ).setMethodCallHandler { call, result ->

            val name = call.argument<String>("name")
            val mime: String?
            val write: ((OutputStream) -> Unit)?

            when (call.method) {

                "save" -> {

                    val bytes =
                        call.argument<ByteArray>("bytes")

                    mime = call.argument<String>("mime")

                    write = bytes?.let { content ->
                        { stream -> stream.write(content) }
                    }
                }

                "savePdf" -> {

                    mime = "application/pdf"

                    write = ReportPdf.from(call)
                        ?.let { report -> report::write }
                }

                else -> {

                    result.notImplemented()

                    return@setMethodCallHandler
                }
            }

            if (write == null ||
                name == null ||
                mime == null
            ) {

                result.error(
                    "invalid_report",
                    "File rekap tidak valid.",
                    null
                )

            } else if (pendingExport != null) {

                result.error(
                    "export_busy",
                    "Ekspor sedang berjalan.",
                    null
                )

            } else {

                val intent = Intent(
                    Intent.ACTION_CREATE_DOCUMENT
                ).apply {

                    addCategory(
                        Intent.CATEGORY_OPENABLE
                    )

                    type = mime

                    putExtra(
                        Intent.EXTRA_TITLE,
                        name
                    )
                }

                pendingExport = PendingExport(
                    write,
                    result
                )

                try {

                    startActivityForResult(
                        intent,
                        exportRequestCode
                    )

                } catch (error: ActivityNotFoundException) {

                    pendingExport = null

                    result.error(
                        "no_file_picker",
                        "Pemilih lokasi file tidak tersedia.",
                        null
                    )
                }
            }
        }

        // Fitur impor notifikasi pembayaran.
        MethodChannel(
            messenger,
            "moneybook/notification_import"
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "accessGranted" -> {
                    result.success(
                        PaymentNotifications.accessGranted(this)
                    )
                }

                "selected" -> {
                    result.success(
                        PaymentNotifications
                            .selected(this)
                            .toList()
                    )
                }

                "setSelected" -> {

                    PaymentNotifications.setSelected(
                        this,
                        call.arguments<List<String>>().orEmpty()
                    )

                    result.success(null)
                }

                "drafts" -> {
                    result.success(
                        PaymentNotifications.drafts(this)
                    )
                }

                "remove" -> {

                    val id = call.arguments<String>()

                    if (id == null) {

                        result.error(
                            "invalid_argument",
                            "ID draf diperlukan.",
                            null
                        )

                    } else {

                        PaymentNotifications.remove(
                            this,
                            id
                        )

                        result.success(null)
                    }
                }

                "openSettings" -> {

                    try {

                        startActivity(
                            Intent(
                                Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS
                            )
                        )

                        result.success(null)

                    } catch (_: ActivityNotFoundException) {

                        result.error(
                            "settings_unavailable",
                            "Pengaturan tidak tersedia.",
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Uses FlutterActivity's legacy activity result dispatch")
    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {

        super.onActivityResult(
            requestCode,
            resultCode,
            data
        )

        if (requestCode != exportRequestCode) return

        val export = pendingExport ?: return

        pendingExport = null

        val uri = data?.data

        if (resultCode != Activity.RESULT_OK ||
            uri == null
        ) {

            export.result.success(false)

            return
        }

        Thread {

            try {

                val output =
                    contentResolver.openOutputStream(uri)
                        ?: throw IOException(
                            "Output stream unavailable"
                        )

                output.use(export.write)

                export.result.success(true)

            } catch (error: Exception) {

                runCatching {
                    DocumentsContract.deleteDocument(
                        contentResolver,
                        uri
                    )
                }

                export.result.error(
                    "export_failed",
                    "File rekap tidak berhasil disimpan.",
                    null
                )
            }
        }.start()
    }
}
