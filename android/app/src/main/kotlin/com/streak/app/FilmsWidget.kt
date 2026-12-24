package com.streak.app

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.fillMaxSize

class FilmsWidget : GlanceAppWidget() {

    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val appWidgetId = GlanceAppWidgetManager(context).getAppWidgetId(id)
        provideContent {
            currentState(GlanceWidgets.REVISION)
            Content(context, WidgetStyle.loadFor(context, appWidgetId))
        }
    }

    @Composable
    private fun Content(context: Context, style: WidgetStyle) {
        val data = FilmsCard.load(context)
        val size = LocalSize.current
        WidgetSurface(style) {
            Box(
                modifier = GlanceModifier.fillMaxSize().clickable(openPageAction(context, "films")),
                contentAlignment = Alignment.Center,
            ) {
                if (data == null) {
                    EmptyNote("Open Streak Goals to load your films", style)
                } else {
                    Drawn(
                        FilmsCard.draw(context, data, style, size.width.value, size.height.value),
                        WidgetDraw.density(context),
                        FilmsCard.describe(data),
                    )
                }
            }
        }
    }
}
