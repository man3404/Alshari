package com.example.liver

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * اختيار نغمة منبّه المهام:
 *  - pickFile   → ملفات الجوال (أي ملف صوتي: دعاء، نغمة...)
 *                 يُنسخ إلى مجلد Alarms في الجوال حتى يستطيع النظام تشغيله
 *  - pickSystem → قائمة نغمات المنبّه في الجوال
 */
class MainActivity : FlutterFragmentActivity() {

    private val channelName = "my_smart_app/alarm_tone"
    private val reqFile = 7301
    private val reqSystem = 7302
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (pending != null) {
                    result.error("busy", "نافذة الاختيار مفتوحة", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "pickFile" -> {
                        pending = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "audio/*"
                        }
                        startActivityForResult(intent, reqFile)
                    }
                    "pickSystem" -> {
                        pending = result
                        val current = call.argument<String>("current")
                        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "نغمة منبّه المهام")
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                            if (!current.isNullOrEmpty()) {
                                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, Uri.parse(current))
                            }
                        }
                        startActivityForResult(intent, reqSystem)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reqFile && requestCode != reqSystem) return
        val result = pending ?: return
        pending = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(null) // ألغى المستخدم
            return
        }

        if (requestCode == reqSystem) {
            @Suppress("DEPRECATION")
            val uri: Uri? = data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
            if (uri == null) {
                result.success(null)
                return
            }
            result.success(mapOf("uri" to uri.toString(), "title" to toneTitle(uri)))
            return
        }

        // ملف من الجوال
        val source = data.data
        if (source == null) {
            result.success(null)
            return
        }
        val name = displayName(source)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "يحتاج أندرويد 10 أو أحدث", null)
            return
        }
        // النسخ عملية ملفات → خيط منفصل
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val added = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    copyToAlarms(source, name ?: "alarm_tone")
                } else {
                    throw IllegalStateException("يحتاج أندرويد 10 أو أحدث")
                }
                main.post {
                    result.success(mapOf("uri" to added.toString(), "title" to (name ?: "نغمة مخصصة")))
                }
            } catch (e: Exception) {
                main.post { result.error("copy_failed", e.message ?: "تعذر نسخ الملف الصوتي", null) }
            }
        }.start()
    }

    /** ينسخ الملف إلى مجلد Alarms عبر MediaStore ويعيد رابطاً يقرؤه النظام */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun copyToAlarms(source: Uri, name: String): Uri {
        val resolver = contentResolver
        val mime = resolver.getType(source) ?: "audio/mpeg"
        val ext = when {
            mime.contains("ogg") -> "ogg"
            mime.contains("wav") -> "wav"
            mime.contains("mp4") || mime.contains("m4a") || mime.contains("aac") -> "m4a"
            else -> "mp3"
        }
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, "$name.$ext")
            put(MediaStore.Audio.Media.TITLE, name)
            put(MediaStore.Audio.Media.MIME_TYPE, mime)
            put(MediaStore.Audio.Media.RELATIVE_PATH, "Alarms/")
            put(MediaStore.Audio.Media.IS_ALARM, 1)
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val target = resolver.insert(collection, values)
            ?: throw IllegalStateException("تعذر إنشاء ملف النغمة")
        try {
            resolver.openInputStream(source).use { input ->
                resolver.openOutputStream(target).use { output ->
                    if (input == null || output == null) {
                        throw IllegalStateException("تعذر قراءة الملف الصوتي")
                    }
                    input.copyTo(output)
                }
            }
            values.clear()
            values.put(MediaStore.Audio.Media.IS_PENDING, 0)
            resolver.update(target, values, null, null)
            return target
        } catch (e: Exception) {
            resolver.delete(target, null, null)
            throw e
        }
    }

    private fun toneTitle(uri: Uri): String = try {
        RingtoneManager.getRingtone(this, uri)?.getTitle(this) ?: "نغمة مخصصة"
    } catch (e: Exception) {
        "نغمة مخصصة"
    }

    private fun displayName(uri: Uri): String? = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0)?.substringBeforeLast('.') else null
        }
    } catch (e: Exception) {
        null
    }
}