package com.mflip.game

import android.app.Activity
import android.app.PendingIntent
import android.content.*
import android.database.MatrixCursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

// A single expiring, read-only URI. No PNG is written to the app filesystem.
class CardProvider : ContentProvider() {
    companion object {
        @Volatile private var item: Pair<Uri, ByteArray>? = null
        fun available(uri: Uri) = item?.first == uri
        fun clear() { item = null }
        fun expose(uri: Uri, bytes: ByteArray) {
            item = uri to bytes
            Handler(Looper.getMainLooper()).postDelayed({
                if (item?.first == uri) clear()
            }, 120000)
        }
    }
    override fun onCreate() = true
    override fun getType(uri: Uri) = "image/png"
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): MatrixCursor? {
        val data = item?.takeIf { it.first == uri } ?: return null
        val cols = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(cols).apply {
            addRow(cols.map { when(it) {
                OpenableColumns.DISPLAY_NAME -> "mFlip.png"
                OpenableColumns.SIZE -> data.second.size
                else -> null
            } })
        }
    }
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val data = item?.takeIf { it.first == uri && mode == "r" }
            ?: throw java.io.FileNotFoundException()
        return openPipeHelper(uri, "image/png", null, data.second) { out, _, _, _, bytes ->
            runCatching { ParcelFileDescriptor.AutoCloseOutputStream(out).use { it.write(bytes) } }
        }
    }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}

class CardChosen : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.hasExtra(Intent.EXTRA_CHOSEN_COMPONENT)) CardExport.chosen(intent.data)
    }
}

object CardExport {
    private const val SHARE = 8213
    private const val SAVE = 8214
    private var pending: MethodChannel.Result? = null
    private var saving: ByteArray? = null
    private var uri: Uri? = null
    private val main = Handler(Looper.getMainLooper())
    private fun finish(state: String) {
        val callback = pending
        pending = null
        saving = null
        uri = null
        callback?.success(state)
    }
    fun chosen(value: Uri?) {
        if (value != null && value == uri) {
            finish(if (CardProvider.available(value)) "handoff" else "failed")
        }
    }
    fun bind(activity: Activity, channel: MethodChannel) {
        appResolver = activity.applicationContext.contentResolver
        channel.setMethodCallHandler { call, reply ->
            if (call.method == "clear") {
                CardProvider.clear()
                finish("cancelled")
                reply.success(null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("png")
            if (pending != null || bytes == null || bytes.size > 6000000) {
                reply.success("failed")
                return@setMethodCallHandler
            }
            pending = reply
            try {
                if (call.method == "save") {
                    val create = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/png"
                        putExtra(Intent.EXTRA_TITLE, "mFlip.png")
                    }
                    saving = bytes
                    activity.startActivityForResult(create, SAVE)
                } else {
                    val path = Uri.parse("content://${activity.packageName}.cards/${UUID.randomUUID()}/mFlip.png")
                    uri = path
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, path)
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("caption"))
                        clipData = ClipData.newUri(activity.contentResolver, "mFlip", path)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    if (send.resolveActivity(activity.packageManager) == null) {
                        finish("unavailable")
                        return@setMethodCallHandler
                    }
                    CardProvider.expose(path, bytes)
                    val chosen = Intent(activity, CardChosen::class.java).setData(path)
                    val flags = PendingIntent.FLAG_ONE_SHOT or
                        (if (android.os.Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
                    val sender = PendingIntent.getBroadcast(activity, SHARE, chosen, flags)
                    activity.startActivityForResult(Intent.createChooser(send,"Share mFlip",sender.intentSender), SHARE)
                }
            } catch (_: ActivityNotFoundException) {
                CardProvider.clear()
                finish("unavailable")
            } catch (_: Exception) {
                CardProvider.clear()
                finish("failed")
            }
        }
    }
    fun result(code: Int, status: Int, data: Intent?): Boolean {
        if (code == SHARE) {
            val original = uri
            main.postDelayed({
                if (original != null && original == uri) {
                    CardProvider.clear()
                    finish("cancelled")
                }
            }, 700)
            return true
        }
        if (code != SAVE) return false
        val file = data?.data
        val bytes = saving
        val callback = pending
        if (status != Activity.RESULT_OK || file == null || bytes == null) {
            finish("cancelled")
        } else {
            val resolver = appResolver
            Thread {
                val ok = runCatching {
                    requireNotNull(resolver?.openOutputStream(file,"wt")).use { it.write(bytes) }
                }.isSuccess
                main.post { if (pending === callback) finish(if (ok) "saved" else "failed") }
            }.start()
        }
        return true
    }
    private var appResolver: ContentResolver? = null
}
