package com.ravishankarpal.time_logger

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

object NotificationHelper {
    const val CHANNEL_ID = "time_logger_quick_capture_v2"
    const val NOTIFICATION_ID = 1001
    const val KEY_TEXT_REPLY = "key_quick_log_reply"
    const val ACTION_QUICK_REPLY = "com.ravishankarpal.time_logger.ACTION_QUICK_REPLY"
    const val ACTION_QUICK_OUTCOME = "com.ravishankarpal.time_logger.ACTION_QUICK_OUTCOME"
    const val EXTRA_OUTCOME = "extra_outcome"
    const val EXTRA_SOURCE = "extra_source"

    private const val FLUTTER_PREFS = "FlutterSharedPreferences"
    private const val PENDING_JSON_KEY = "flutter.native_pending_json"

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Quick Event Logger",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Log events from the lock screen or notification shade"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null, null)
                enableVibration(false)
            }
            manager.createNotificationChannel(channel)
        }
    }

    fun showQuickCaptureNotification(context: Context, statusText: String? = null) {
        ensureChannel(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("start_voice", true)
        }
        val openPending = PendingIntent.getActivity(
            context,
            0,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // Outcome buttons with inline RemoteInput so user can type an optional note
        val goodAction = buildOutcomeAction(context, 1, "+ Good", 2)
        val neutralAction = buildOutcomeAction(context, 0, "0 Neutral", 3)
        val badAction = buildOutcomeAction(context, -1, "- Bad", 4)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        val notification = builder
            .setSmallIcon(android.R.drawable.ic_menu_edit)
            .setContentTitle("Time Logger")
            .setContentText(statusText ?: "Tap here to speak, or use + Good / 0 Neutral / - Bad")
            .setContentIntent(openPending)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(goodAction)
            .addAction(neutralAction)
            .addAction(badAction)
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }

    private fun buildOutcomeAction(
        context: Context,
        outcome: Int,
        label: String,
        requestCode: Int
    ): Notification.Action {
        val intent = Intent(context, QuickLogReceiver::class.java).apply {
            action = ACTION_QUICK_OUTCOME
            putExtra(EXTRA_OUTCOME, outcome)
            putExtra(EXTRA_SOURCE, "notification")
        }
        val pending = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        )
        val remoteInput = android.app.RemoteInput.Builder(KEY_TEXT_REPLY)
            .setLabel("Note for $label (or send blank)")
            .build()
        return Notification.Action.Builder(
            android.R.drawable.ic_menu_add,
            label,
            pending
        ).addRemoteInput(remoteInput).build()
    }

    fun saveNativeLog(
        context: Context,
        event: String,
        outcome: Int,
        category: String = "personal",
        source: String = "notification"
    ) {
        val prefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val existingStr = prefs.getString(PENDING_JSON_KEY, null)
        val arr = if (!existingStr.isNullOrEmpty()) JSONArray(existingStr) else JSONArray()

        val now = Date()
        val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }

        val obj = JSONObject().apply {
            put("id", System.currentTimeMillis().toString())
            put("timestamp", isoFormat.format(now))
            put("event", event)
            put("category", category)
            put("outcome", outcome)
            put("source", source)
            put("synced", false)
        }
        arr.put(obj)
        prefs.edit().putString(PENDING_JSON_KEY, arr.toString()).apply()
    }
}
