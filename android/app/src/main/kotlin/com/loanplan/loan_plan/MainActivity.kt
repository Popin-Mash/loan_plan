package com.loanplan.loan_plan

import android.app.Activity
import android.content.Intent
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private data class PdfDownload(
        val bytes: ByteArray,
        val result: MethodChannel.Result,
    )

    private var pendingDownload: PdfDownload? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.loanplan.loan_plan/pdf_download",
        )
        channel.setMethodCallHandler { call, result ->
            if (call.method != "savePdf") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val name = call.argument<String>("name")
            val bytes = call.argument<ByteArray>("bytes")
            when {
                name.isNullOrBlank() || bytes == null || bytes.isEmpty() ->
                    result.error("invalid_pdf", "A PDF file is required.", null)
                pendingDownload != null ->
                    result.error("download_busy", "A PDF download is in progress.", null)
                else -> choosePdfDestination(name, PdfDownload(bytes, result))
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun choosePdfDestination(name: String, download: PdfDownload) {
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/pdf"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        pendingDownload = download
        try {
            startActivityForResult(intent, CREATE_PDF)
        } catch (error: Exception) {
            pendingDownload = null
            download.result.error("file_picker_failed", error.message, null)
        }
    }

    @Deprecated("FlutterActivity forwards activity results to its plugins.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != CREATE_PDF) return
        val download = pendingDownload ?: return
        if (resultCode != Activity.RESULT_OK) {
            pendingDownload = null
            download.result.success(false)
            return
        }

        val uri = data?.data
        if (uri == null) {
            pendingDownload = null
            download.result.error("file_picker_failed", "No destination was selected.", null)
            return
        }
        Thread {
            val written = runCatching {
                val stream = contentResolver.openOutputStream(uri)
                    ?: throw IOException("Could not open the selected file.")
                stream.use { it.write(download.bytes) }
            }
            if (written.isFailure) {
                runCatching { DocumentsContract.deleteDocument(contentResolver, uri) }
            }
            runOnUiThread {
                if (pendingDownload === download) {
                    pendingDownload = null
                    written.fold(
                        onSuccess = { download.result.success(true) },
                        onFailure = { download.result.error("save_failed", it.message, null) },
                    )
                }
            }
        }.start()
    }

    override fun onDestroy() {
        pendingDownload?.result?.success(false)
        pendingDownload = null
        super.onDestroy()
    }

    private companion object {
        const val CREATE_PDF = 7412
    }
}
