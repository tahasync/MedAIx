package com.tahasync.medaix

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import java.text.NumberFormat
import java.util.Locale
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class MedAIxQuickHydrationWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_medaix_hydration)
            val water = widgetData.getInt("waterMl", 0)
            val goal = widgetData.getInt("waterGoalMl", 0)
            val score = widgetData.getInt("habitScore", 0).coerceIn(0, 100)
            val progress = if (goal > 0) (water.toLong() * 100 / goal).toInt().coerceIn(0, 100) else 0
            views.setTextViewText(R.id.hydration_widget_total, "${NumberFormat.getIntegerInstance(Locale.getDefault()).format(water)} / ${NumberFormat.getIntegerInstance(Locale.getDefault()).format(goal)} ml")
            views.setTextViewText(R.id.hydration_widget_score, "${if (goal > 0) progress else score}%")
            views.setProgressBar(R.id.hydration_widget_progress, 100, progress, false)
            views.setContentDescription(
                R.id.hydration_widget_root,
                "MedAIx water. $water of $goal millilitres, $progress percent of goal.",
            )
            views.setContentDescription(R.id.hydration_widget_add_250, "Add 250 millilitres of water")
            views.setContentDescription(R.id.hydration_widget_add_500, "Add 500 millilitres of water")
            views.setOnClickPendingIntent(
                R.id.hydration_widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("medaix://app/wellness")),
            )
            views.setOnClickPendingIntent(R.id.hydration_widget_add_250, action(context, "water250"))
            views.setOnClickPendingIntent(R.id.hydration_widget_add_500, action(context, "water500"))
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun action(context: Context, name: String) = HomeWidgetBackgroundIntent.getBroadcast(
        context,
        Uri.parse("medaix://$name"),
    )
}
