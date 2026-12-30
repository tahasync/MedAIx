package com.tahasync.medaix

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.NumberFormat
import java.util.Locale

class MedAIxWellnessHubWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_medaix_wellness_hub)
            val sleep = widgetData.getInt("sleepMinutes", 0)
            val score = widgetData.getInt("habitScore", 0).coerceIn(0, 100)
            val water = widgetData.getInt("waterMl", 0)
            val steps = widgetData.getInt("steps", 0)
            val movement = widgetData.getInt("exerciseMinutes", 0)
            val source = widgetData.getString("lastSyncedLabel", "").orEmpty()
            val numberFormat = NumberFormat.getIntegerInstance(Locale.getDefault())
            val sleepHours = sleep / 60
            val sleepMinutes = sleep % 60
            val sleepValue = if (sleep <= 0) "Not logged" else if (sleepMinutes == 0) "${numberFormat.format(sleepHours)} h" else "${numberFormat.format(sleepHours)} h ${numberFormat.format(sleepMinutes)} m"
            views.setTextViewText(R.id.wellness_hub_score, "$score% today")
            views.setProgressBar(R.id.wellness_hub_progress, 100, score, false)
            views.setTextViewText(R.id.wellness_hub_source, if (source.isBlank()) "Today · Local tracking" else "Synced · $source")
            views.setTextViewText(R.id.wellness_hub_water, "${numberFormat.format(water)} ml")
            views.setTextViewText(R.id.wellness_hub_steps, numberFormat.format(steps))
            views.setTextViewText(R.id.wellness_hub_sleep, sleepValue)
            views.setTextViewText(R.id.wellness_hub_movement, "$movement min")
            views.setContentDescription(
                R.id.wellness_hub_widget_root,
                "MedAIx Wellness. Daily score $score percent. Water $water millilitres, steps $steps, sleep $sleepValue, movement $movement minutes.",
            )
            views.setContentDescription(R.id.wellness_hub_add_250, "Add 250 millilitres of water")
            views.setContentDescription(R.id.wellness_hub_add_500, "Add 500 millilitres of water")
            views.setContentDescription(R.id.wellness_hub_walk, "Log a 10 minute walk")
            views.setContentDescription(R.id.wellness_hub_sync, "Sync wellness data")
            views.setOnClickPendingIntent(
                R.id.wellness_hub_widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("medaix://app/wellness")),
            )
            views.setOnClickPendingIntent(R.id.wellness_hub_add_250, action(context, "water250"))
            views.setOnClickPendingIntent(R.id.wellness_hub_add_500, action(context, "water500"))
            views.setOnClickPendingIntent(R.id.wellness_hub_walk, action(context, "walk10"))
            views.setOnClickPendingIntent(R.id.wellness_hub_sync, action(context, "sync"))
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun action(context: Context, name: String) = HomeWidgetBackgroundIntent.getBroadcast(
        context,
        Uri.parse("medaix://$name"),
    )
}
