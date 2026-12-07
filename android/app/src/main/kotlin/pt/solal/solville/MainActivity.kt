package pt.solal.solville

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
  companion object {
    private const val COMMUNITY_CHANNEL = "pt.solal.solville/community"
    private const val FEEDBACK_EMAIL = "solal.studios.contact@gmail.com"
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      COMMUNITY_CHANNEL
    ).setMethodCallHandler { call, result ->
      when (call.method) {
        "shareText" -> {
          val text = call.argument<String>("text")
          val subject = call.argument<String>("subject")
          if (text.isNullOrBlank()) {
            result.success(false)
            return@setMethodCallHandler
          }
          val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (!subject.isNullOrBlank()) {
              putExtra(Intent.EXTRA_SUBJECT, subject)
            }
          }
          val chooser = Intent.createChooser(sendIntent, subject ?: "Solville")
          try {
            startActivity(chooser)
            result.success(true)
          } catch (_: ActivityNotFoundException) {
            result.success(false)
          } catch (_: SecurityException) {
            result.success(false)
          }
        }

        "sendFeedbackEmail" -> {
          val subject = call.argument<String>("subject") ?: "Solville Feedback"
          val body = call.argument<String>("body") ?: ""
          val mailtoUri = Uri.parse(
            "mailto:$FEEDBACK_EMAIL?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}"
          )
          val emailIntent = Intent(Intent.ACTION_SENDTO, mailtoUri).apply {
            putExtra(Intent.EXTRA_EMAIL, arrayOf(FEEDBACK_EMAIL))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
          }
          try {
            startActivity(emailIntent)
            result.success(true)
          } catch (_: ActivityNotFoundException) {
            result.success(false)
          } catch (_: SecurityException) {
            result.success(false)
          }
        }

        "savePostcardPng" -> {
          val bytes = call.argument<ByteArray>("bytes")
          val rawName = call.argument<String>("fileName") ?: "solville_postcard.png"
          if (bytes == null || bytes.isEmpty()) {
            result.success(null)
            return@setMethodCallHandler
          }
          val safeName = rawName
            .replace(Regex("[^A-Za-z0-9._-]"), "_")
            .ifBlank { "solville_postcard.png" }
          val savedPath = savePngBytes(bytes, safeName)
          result.success(savedPath)
        }

        else -> result.notImplemented()
      }
    }
  }

  private fun savePngBytes(bytes: ByteArray, fileName: String): String? {
    return try {
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
          put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
          put(MediaStore.Images.Media.MIME_TYPE, "image/png")
          put(
            MediaStore.Images.Media.RELATIVE_PATH,
            "${Environment.DIRECTORY_PICTURES}/Solville"
          )
          put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
          ?: return null
        resolver.openOutputStream(uri)?.use { stream ->
          stream.write(bytes)
          stream.flush()
        } ?: return null
        values.clear()
        values.put(MediaStore.Images.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        "${Environment.DIRECTORY_PICTURES}/Solville/$fileName"
      } else {
        val dir = getExternalFilesDir(Environment.DIRECTORY_PICTURES) ?: filesDir
        if (!dir.exists()) {
          dir.mkdirs()
        }
        val outFile = File(dir, fileName)
        outFile.writeBytes(bytes)
        outFile.absolutePath
      }
    } catch (_: Exception) {
      null
    }
  }
}
