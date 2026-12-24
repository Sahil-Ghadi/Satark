package com.phishguard.phishguard

import android.Manifest
import android.content.Intent
import android.content.ComponentName
import android.net.Uri
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Keep the original application ID so existing installations upgrade in place.
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var ready = false
    private var sharedText: String? = null
    private var sharedImage: String? = null
    private var permissionResult: MethodChannel.Result? = null
    private var monitoringRequest = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        cacheDir.listFiles()?.filter { it.name.startsWith("satark_shared_") && it.lastModified() < System.currentTimeMillis() - 3600000 }?.forEach { it.delete() }
        receiveIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveIntent(intent)
    }

    private fun receiveIntent(value: Intent?) {
        val text = when (value?.action) {
            Intent.ACTION_VIEW -> value.dataString
            Intent.ACTION_SEND -> if (value.type == "text/plain") value.getStringExtra(Intent.EXTRA_TEXT) else null
            else -> null
        }
        if (!text.isNullOrBlank()) {
            if (ready) channel?.invokeMethod("onSharedTextReceived", text) else sharedText = text
        }
        if (value?.action == Intent.ACTION_SEND && value.type?.startsWith("image/") == true) {
            try {
                @Suppress("DEPRECATION")
                val uri = value.getParcelableExtra<android.net.Uri>(Intent.EXTRA_STREAM) ?: return
                val output = File.createTempFile("satark_shared_", ".image", cacheDir)
                try {
                    contentResolver.openInputStream(uri)?.use { input ->
                        output.outputStream().use { destination ->
                            val buffer = ByteArray(65536)
                            var total = 0
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                total += count
                                if (total > 15 * 1024 * 1024) throw IllegalArgumentException("Image too large")
                                destination.write(buffer, 0, count)
                            }
                        }
                    } ?: throw IllegalArgumentException("Image unavailable")
                    if (ready) channel?.invokeMethod("onSharedImageReceived", output.absolutePath) else sharedImage = output.absolutePath
                } catch (error: Exception) {
                    output.delete()
                    android.util.Log.w("SatarkShare", "Shared image unavailable: ${error.javaClass.simpleName}")
                    if (ready) channel?.invokeMethod("onShareError", "ocr_empty")
                }
            } catch (error: Exception) {
                android.util.Log.w("SatarkShare", "Shared image unavailable: ${error.javaClass.simpleName}")
                if (ready) channel?.invokeMethod("onShareError", "ocr_empty")
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.phishguard.phishguard/sms")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedText" -> { ready = true; result.success(sharedText); sharedText = null }
                "getInitialSharedImage" -> { result.success(sharedImage); sharedImage = null }
                "hasSmsPermissions" -> result.success(granted(Manifest.permission.READ_SMS))
                "requestSmsPermissions" -> requestPermissionsFor(result, false)
                "getSmsMonitoring" -> result.success(getSharedPreferences("satark", MODE_PRIVATE).getBoolean("sms_reminders", false))
                "configureSmsMonitoring" -> {
                    if (call.argument<Boolean>("enabled") == true) requestPermissionsFor(result, true)
                    else { getSharedPreferences("satark", MODE_PRIVATE).edit().putBoolean("sms_reminders", false).apply(); result.success(false) }
                }
                "getInboxMessages" -> result.success(inbox((call.argument<Int>("limit") ?: 35).coerceIn(1, 50)))
                "openWebsite", "openPayment" -> {
                    val raw = call.argument<String>("url") ?: ""
                    val uri = Uri.parse(raw)
                    val allowed = if (call.method == "openPayment") uri.scheme == "upi" && uri.host == "pay"
                                  else uri.scheme in listOf("http", "https") && !uri.host.isNullOrBlank() && uri.userInfo.isNullOrEmpty()
                    if (!allowed) result.success(false)
                    else {
                        try {
                            val target = Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE)
                            val chooser = Intent.createChooser(target, "Satark")
                            if (Build.VERSION.SDK_INT >= 24) chooser.putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(ComponentName(this, MainActivity::class.java)))
                            startActivity(chooser)
                            result.success(true)
                        } catch (error: Exception) { result.success(false) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun granted(permission: String) = ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun requestPermissionsFor(result: MethodChannel.Result, monitoring: Boolean) {
        if (permissionResult != null) { result.error("permission_pending", "Another permission request is pending", null); return }
        val permissions = if (monitoring) mutableListOf(Manifest.permission.RECEIVE_SMS) else mutableListOf(Manifest.permission.READ_SMS)
        if (monitoring && Build.VERSION.SDK_INT >= 33) permissions.add(Manifest.permission.POST_NOTIFICATIONS)
        if (permissions.all { granted(it) }) {
            if (monitoring) getSharedPreferences("satark", MODE_PRIVATE).edit().putBoolean("sms_reminders", true).apply()
            result.success(true)
            return
        }
        permissionResult = result
        monitoringRequest = monitoring
        ActivityCompat.requestPermissions(this, permissions.toTypedArray(), 201)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 201) {
            val accepted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            if (monitoringRequest) getSharedPreferences("satark", MODE_PRIVATE).edit().putBoolean("sms_reminders", accepted).apply()
            permissionResult?.success(accepted)
            permissionResult = null
        }
    }

    private fun inbox(limit: Int): List<Map<String, Any>> {
        if (!granted(Manifest.permission.READ_SMS)) return emptyList()
        val messages = mutableListOf<Map<String, Any>>()
        contentResolver.query(Telephony.Sms.Inbox.CONTENT_URI, arrayOf("address", "body", "date"), null, null, "date DESC")?.use { cursor ->
            while (cursor.moveToNext() && messages.size < limit) {
                messages.add(mapOf("sender" to (cursor.getString(0) ?: ""), "body" to (cursor.getString(1) ?: ""), "timestamp" to cursor.getLong(2)))
            }
        }
        return messages
    }
}
