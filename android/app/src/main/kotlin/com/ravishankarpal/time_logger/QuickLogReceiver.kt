package com.ravishankarpal.time_logger

import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class QuickLogReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val source = intent.getStringExtra(NotificationHelper.EXTRA_SOURCE) ?: "notification"
        val timeLabel = SimpleDateFormat("hh:mm a", Locale.getDefault()).format(Date())

        when (intent.action) {
            NotificationHelper.ACTION_QUICK_REPLY -> {
                val results = RemoteInput.getResultsFromIntent(intent)
                val rawText = results?.getCharSequence(NotificationHelper.KEY_TEXT_REPLY)?.toString()?.trim()
                if (!rawText.isNullOrEmpty()) {
                    var outcome = 0
                    var cleaned = rawText
                    when {
                        rawText.startsWith("+1") || rawText.startsWith("+") -> {
                            outcome = 1
                            cleaned = rawText.removePrefix("+1").removePrefix("+").trim()
                        }
                        rawText.startsWith("-1") || rawText.startsWith("-") -> {
                            outcome = -1
                            cleaned = rawText.removePrefix("-1").removePrefix("-").trim()
                        }
                    }
                    if (cleaned.isEmpty()) cleaned = "Quick note"
                    NotificationHelper.saveNativeLog(
                        context = context,
                        event = cleaned,
                        outcome = outcome,
                        source = source
                    )
                    NotificationHelper.showQuickCaptureNotification(
                        context,
                        "Logged at $timeLabel: $cleaned"
                    )
                }
            }

            NotificationHelper.ACTION_QUICK_OUTCOME -> {
                val outcome = intent.getIntExtra(NotificationHelper.EXTRA_OUTCOME, 0)
                val results = RemoteInput.getResultsFromIntent(intent)
                val note = results?.getCharSequence(NotificationHelper.KEY_TEXT_REPLY)?.toString()?.trim()
                val fallbackLabel = when {
                    outcome > 0 -> "Good moment"
                    outcome < 0 -> "Bad moment"
                    else -> "Neutral moment"
                }
                val finalEvent = if (!note.isNullOrEmpty()) note else fallbackLabel
                NotificationHelper.saveNativeLog(
                    context = context,
                    event = finalEvent,
                    outcome = outcome,
                    source = source
                )
                NotificationHelper.showQuickCaptureNotification(
                    context,
                    "Logged ($fallbackLabel) at $timeLabel: $finalEvent"
                )
            }
        }
    }
}
