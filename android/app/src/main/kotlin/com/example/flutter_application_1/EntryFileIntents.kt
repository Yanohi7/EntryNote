package com.example.flutter_application_1

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import androidx.activity.result.contract.ActivityResultContracts
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

internal class EntryFileIntents(private val activity: FragmentActivity) {
    private val files = ArrayList<String>()
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null
    private var pendingSave: Pair<File, MethodChannel.Result>? = null
    private var pendingStructure: MethodChannel.Result? = null
    private var structureDocument: Pair<Uri, ParcelFileDescriptor?>? = null
    private val saveLauncher = activity.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult(),
    ) { selection ->
        val (file, result) = pendingSave ?: return@registerForActivityResult
        val destination = selection.data?.data
        if (selection.resultCode != Activity.RESULT_OK || destination == null) {
            pendingSave = null
            result.success(false)
            return@registerForActivityResult
        }

        val resolver = activity.applicationContext.contentResolver
        worker.execute {
            val saved = try {
                val output = resolver.openOutputStream(destination, "wt")
                    ?: throw IllegalStateException()
                output.use { stream -> file.inputStream().use { it.copyTo(stream) } }
                true
            } catch (_: Exception) {
                runCatching { DocumentsContract.deleteDocument(resolver, destination) }
                false
            }
            main.post {
                pendingSave = null
                if (saved) result.success(true) else result.error("save_failed", null, null)
            }
        }
    }

    private val structureLauncher = activity.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult(),
    ) { selection ->
        val result = pendingStructure ?: return@registerForActivityResult
        val uri = selection.data?.data
        if (selection.resultCode != Activity.RESULT_OK || uri == null) {
            pendingStructure = null
            result.success(null)
            return@registerForActivityResult
        }
        val resolver = activity.applicationContext.contentResolver
        worker.execute {
            val descriptor = runCatching { resolver.openFileDescriptor(uri, "rw") }.getOrNull()
            val path = descriptor?.let { "/proc/self/fd/${it.fd}" }
            val direct = path != null && File(path).isFile && runCatching {
                FileOutputStream(path).use { it.channel.position(0) }
            }.isSuccess
            if (!direct) runCatching { descriptor?.close() }
            main.post {
                structureDocument = uri to descriptor.takeIf { direct }
                pendingStructure = null
                result.success(mapOf("path" to path.takeIf { direct }))
            }
        }
    }

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "entries/entry_files").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeFiles" -> {
                        result.success(files.toList())
                        files.clear()
                    }
                    "saveFile" -> saveFile(
                        call.argument<String>("path"),
                        call.argument<String>("mimeType"),
                        result,
                    )
                    "availableImportBytes" -> result.success(
                        StatFs(activity.applicationContext.filesDir.absolutePath).availableBytes,
                    )
                    "chooseStructureDestination" -> chooseStructureDestination(
                        call.argument<String>("name") ?: "EntryNote.zip", result,
                    )
                    "finishStructureDestination" -> finishStructureDestination(
                        call.argument<Boolean>("commit") == true,
                        call.argument<String>("from"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun chooseStructureDestination(name: String, result: MethodChannel.Result) {
        if (pendingStructure != null || structureDocument != null) {
            result.error("picker_busy", null, null)
            return
        }
        pendingStructure = result
        try {
            structureLauncher.launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/zip"
                putExtra(Intent.EXTRA_TITLE, name)
            })
        } catch (_: Exception) {
            pendingStructure = null
            result.error("picker_unavailable", null, null)
        }
    }

    private fun finishStructureDestination(commit: Boolean, from: String?, result: MethodChannel.Result) {
        val (uri, descriptor) = structureDocument ?: run {
            result.success(false)
            return
        }
        structureDocument = null
        val resolver = activity.applicationContext.contentResolver
        worker.execute {
            val saved = try {
                descriptor?.close()
                if (commit && descriptor == null) {
                    val file = from?.let(::File) ?: throw IllegalStateException()
                    val output = resolver.openOutputStream(uri, "wt") ?: throw IllegalStateException()
                    output.use { stream -> file.inputStream().use { it.copyTo(stream) } }
                }
                commit
            } catch (_: Exception) {
                false
            }
            if (!saved) runCatching { DocumentsContract.deleteDocument(resolver, uri) }
            main.post { result.success(saved) }
        }
    }

    private fun saveFile(path: String?, mimeType: String?, result: MethodChannel.Result) {
        if (pendingSave != null) {
            result.error("picker_busy", null, null)
            return
        }
        val file = path?.let { File(it) }
        if (file == null || !file.isFile || mimeType.isNullOrBlank()) {
            result.error("save_failed", null, null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, file.name)
        }
        pendingSave = file to result
        try {
            saveLauncher.launch(intent)
        } catch (_: Exception) {
            pendingSave = null
            result.error("picker_unavailable", null, null)
        }
    }

    fun receive(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        if (uri.scheme != "content" && uri.scheme != "file") return
        val resolver = activity.applicationContext.contentResolver
        worker.execute {
            var file: File? = null
            val received = try {
                var name = uri.lastPathSegment.orEmpty()
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val column = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (column >= 0 && !cursor.isNull(column)) name = cursor.getString(column)
                    }
                }
                if (!name.endsWith(".entrynote", ignoreCase = true) &&
                    intent.type != "application/vnd.entrynote.entry") return@execute
                val destination = File.createTempFile("entrynote-incoming-", ".entrynote", activity.cacheDir)
                file = destination
                val input = resolver.openInputStream(uri) ?: throw IllegalStateException()
                input.use { source ->
                    destination.outputStream().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            val count = source.read(buffer)
                            if (count < 0) break
                            total += count
                            if (total > 520L * 1024 * 1024) throw IllegalArgumentException()
                            output.write(buffer, 0, count)
                        }
                    }
                }
                destination.absolutePath
            } catch (_: Exception) {
                file?.delete()
                ""
            }
            main.post {
                files.add(received)
                channel?.invokeMethod("fileReady", null)
            }
        }
    }
}
