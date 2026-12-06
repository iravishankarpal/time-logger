package com.ravishankarpal.time_logger

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class TimeLoggerWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.time_logger_widget)

            views.setOnClickPendingIntent(
                R.id.btn_good,
                outcomePendingIntent(context, 1, 101)
            )
            views.setOnClickPendingIntent(
                R.id.btn_neutral,
                outcomePendingIntent(context, 0, 102)
            )
            views.setOnClickPendingIntent(
                R.id.btn_bad,
                outcomePendingIntent(context, -1, 103)
            )

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPending = PendingIntent.getActivity(
                context,
                104,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_open_note, openPending)

            val voiceIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("start_voice", true)
            }
            val voicePending = PendingIntent.getActivity(
                context,
                105,
                voiceIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.btn_voice_note, voicePending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun outcomePendingIntent(
        context: Context,
        outcome: Int,
        requestCode: Int
    ): PendingIntent {
        val intent = Intent(context, QuickLogReceiver::class.java).apply {
            action = NotificationHelper.ACTION_QUICK_OUTCOME
            putExtra(NotificationHelper.EXTRA_OUTCOME, outcome)
            putExtra(NotificationHelper.EXTRA_SOURCE, "widget")
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
