package id.ac.moneybook.moneybook_personal

import android.app.Notification
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.Locale

internal object PaymentNotifications {
    private val sources = mapOf("id.dana" to "DANA", "com.gojek.gopay" to "GoPay", "ovo.id" to "OVO")
    private val payment = Regex("""\b(pembayaran|bayar|transfer|transaksi|top\s?up|isi saldo|menerima|terima)\b""")
    private val success = Regex("""\b(berhasil|sukses|diterima|menerima|terima|masuk)\b""")
    private val invalid = Regex("""\b(otp|kode|pin|gagal|batal|promo|voucher|cashback|pending|verifikasi|menunggu)\b""")
    private val incoming = Regex("""\b(menerima|diterima dari|terima dari|masuk ke|uang masuk|saldo masuk)\b""")
    private val nominal = Regex("""(?:^|[^a-z0-9])rp\.?\s*([0-9]+(?:[.]\d{3})*(?:,00)?)(?![\d.,])""")
    private const val MAX_DRAFTS = 50

    private fun prefs(context: Context) = context.getSharedPreferences("moneybook_notification_import", Context.MODE_PRIVATE)

    fun accessGranted(context: Context): Boolean {
        val component = ComponentName(context, PaymentNotificationListener::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            return context.getSystemService(NotificationManager::class.java)
                .isNotificationListenerAccessGranted(component)
        }
        return Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            .orEmpty().split(':').any { ComponentName.unflattenFromString(it) == component }
    }

    fun selected(context: Context): Set<String> =
        prefs(context).getStringSet("selected", emptySet()).orEmpty().toSet()

    @Synchronized
    fun setSelected(context: Context, values: List<String>) {
        val selected = values.filter { it in sources }.toSet()
        val preferences = prefs(context)
        val kept = readRows(context).filter { it.optString("package") in selected }
        preferences.edit().putStringSet("selected", selected)
            .putString("drafts", JSONArray(kept).toString()).apply()
    }

    private fun readRows(context: Context): List<JSONObject> {
        val data = try {
            JSONArray(prefs(context).getString("drafts", "[]"))
        } catch (_: Exception) {
            JSONArray()
        }
        return (0 until data.length()).mapNotNull { data.optJSONObject(it) }
    }

    @Synchronized
    fun drafts(context: Context): List<Map<String, Any>> = readRows(context).map { row ->
        mapOf(
            "id" to row.getString("id"), "source" to row.getString("source"),
            "amount" to row.getLong("amount"), "kind" to row.getString("kind"),
            "date" to row.getLong("date")
        )
    }

    @Synchronized
    fun remove(context: Context, id: String) {
        val kept = readRows(context).filter { it.optString("id") != id }
        prefs(context).edit().putString("drafts", JSONArray(kept).toString()).apply()
    }

    @Synchronized
    fun consider(context: Context, posted: StatusBarNotification) {
        val source = sources[posted.packageName] ?: return
        if (posted.packageName !in selected(context) || posted.isOngoing ||
            posted.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = posted.notification.extras ?: return
        val text = listOf(Notification.EXTRA_TITLE, Notification.EXTRA_TEXT, Notification.EXTRA_BIG_TEXT)
            .mapNotNull { extras.getCharSequence(it)?.toString() }
            .distinct().joinToString(" ").lowercase(Locale.ROOT)
        if (!payment.containsMatchIn(text) || !success.containsMatchIn(text) ||
            invalid.containsMatchIn(text)) return
        val amounts = nominal.findAll(text).mapNotNull {
            it.groupValues[1].substringBefore(',').replace(".", "").toLongOrNull()
        }.distinct().toList()
        val amount = amounts.singleOrNull() ?: return
        if (amount !in 1..9_000_000_000_000L) return
        val kind = if (incoming.containsMatchIn(text)) "income" else "expense"
        val time = posted.notification.`when`.takeIf { it > 0 } ?: posted.postTime
        val hash = MessageDigest.getInstance("SHA-256")
            .digest("${posted.key}:$time:$amount:$kind".toByteArray())
            .take(20).joinToString("") { "%02x".format(it) }
        val id = "notif_$hash"
        val preferences = prefs(context)
        val previous = preferences.getString("seen", "").orEmpty().split(',').filter { it.isNotBlank() }
        if (id in previous) return
        val row = JSONObject().put("id", id).put("source", source).put("amount", amount)
            .put("kind", kind).put("date", posted.postTime).put("package", posted.packageName)
        val drafts = (listOf(row) + readRows(context)).take(MAX_DRAFTS)
        preferences.edit().putString("drafts", JSONArray(drafts).toString())
            .putString("seen", (listOf(id) + previous).take(200).joinToString(",")).apply()
    }
}

class PaymentNotificationListener : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        PaymentNotifications.consider(this, sbn)
    }
}
