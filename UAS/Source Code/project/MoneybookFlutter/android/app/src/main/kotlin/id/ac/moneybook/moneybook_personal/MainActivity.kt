package id.ac.moneybook.moneybook_personal

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "moneybook/notification_import")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "accessGranted" -> result.success(PaymentNotifications.accessGranted(this))
                    "selected" -> result.success(PaymentNotifications.selected(this).toList())
                    "setSelected" -> {
                        PaymentNotifications.setSelected(this, call.arguments<List<String>>().orEmpty())
                        result.success(null)
                    }
                    "drafts" -> result.success(PaymentNotifications.drafts(this))
                    "remove" -> {
                        val id = call.arguments<String>()
                        if (id == null) result.error("invalid_argument", "ID draf diperlukan.", null)
                        else {
                            PaymentNotifications.remove(this, id)
                            result.success(null)
                        }
                    }
                    "openSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("settings_unavailable", "Pengaturan tidak tersedia.", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
