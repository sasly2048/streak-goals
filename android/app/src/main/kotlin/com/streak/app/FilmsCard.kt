package com.streak.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import org.json.JSONArray
import org.json.JSONObject

/** Draws the film plan card, for the widget and for its preview in the editor. */
object FilmsCard {

    private const val PAD = 16f

    fun load(context: Context): JSONObject? = try {
        context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
            .getString("films_data", null)?.let { JSONObject(it) }
    } catch (e: Exception) {
        null
    }

    fun sample(): JSONObject = JSONObject()
        .put("done", 230).put("total", 920)
        .put("status", "1 of 3 this week · on pace").put("next", "Star Wars")
        .put(
            "lists",
            JSONArray()
                .put(JSONObject().put("name", "Box Office Top 100").put("done", 60).put("total", 100))
                .put(JSONObject().put("name", "Indian Top 100").put("done", 40).put("total", 100))
                .put(JSONObject().put("name", "Letterboxd Top 500").put("done", 125).put("total", 500))
                .put(JSONObject().put("name", "IMDb Top 250").put("done", 80).put("total", 250)),
        )

    /** Whole percent, rounded down so 100% means every film. */
    fun percent(data: JSONObject): Int {
        val total = data.optInt("total")
        return if (total == 0) 0 else data.optInt("done") * 100 / total
    }

    fun describe(data: JSONObject): String =
        "${percent(data)}% complete, ${data.optInt("done")} of ${data.optInt("total")} films. " +
            "${data.optString("status")}. Next: ${data.optString("next")}"

    fun draw(context: Context, data: JSONObject, style: WidgetStyle, widthDp: Float, heightDp: Float): Bitmap {
        val d = WidgetDraw.density(context)
        val scale = WidgetDraw.textScale(context)
        val bitmap = Bitmap.createBitmap(
            (widthDp * d).toInt().coerceAtLeast(1),
            (heightDp * d).toInt().coerceAtLeast(1),
            Bitmap.Config.ARGB_8888,
        )
        val canvas = Canvas(bitmap)
        fun put(part: Bitmap, x: Float, y: Float) = canvas.drawBitmap(part, x * d, y * d, null)
        fun high(part: Bitmap) = part.height / d

        val inner = heightDp - PAD * 2
        val wide = widthDp >= 210f
        val ring = minOf(inner, if (wide) widthDp * 0.36f else widthDp - PAD * 2).coerceIn(40f, 150f)
        val percent = percent(data)
        val ringX = if (wide) PAD else (widthDp - ring) / 2
        put(
            WidgetDraw.ring(context, percent / 100f, ring, ring * 0.1f, style.content, "$percent%", ring * 0.25f / scale),
            ringX, (heightDp - ring) / 2,
        )
        if (!wide) return bitmap

        val x = PAD + ring + 16f
        val room = widthDp - x - PAD
        val done = data.optInt("done").toString()
        val next = data.optString("next")
        val lists = data.optJSONArray("lists") ?: JSONArray()

        // As many lists as fit, then the largest text that still fits them.
        fun head(u: Float) = WidgetDraw.lineDp(context, 28f * u, 800) +
            WidgetDraw.lineDp(context, 11.5f * u, 650) +
            if (next.isEmpty()) 0f else WidgetDraw.lineDp(context, 11.5f * u, 600)
        fun row(u: Float) = WidgetDraw.lineDp(context, 11f * u, 650) + 9f * u
        val rows = ((inner - head(1f) - 6f) / row(1f)).toInt().coerceIn(0, lists.length())
        fun total(u: Float) = head(u) + if (rows > 0) 6f * u + rows * row(u) - 4f * u else 0f
        val u = generateSequence(1.3f) { it - 0.02f }.first { it <= 1f || total(it) <= inner }

        val big = WidgetDraw.text(context, done, 28f * u, style.content, 800, room)
        val of = " / ${data.optInt("total")} films"
        val left = room - big.width / d
        val ofSize = WidgetDraw.fit(context, of, 14f * u, 10f, 700, left)
        val lift = WidgetDraw.descentDp(context, 28f * u, 800) - WidgetDraw.descentDp(context, ofSize, 700)
        val small = WidgetDraw.text(context, of, ofSize, style.muted, 700, left)
        val line = data.optString("status")
        val status = WidgetDraw.text(
            context, line, WidgetDraw.fit(context, line, 11.5f * u, 10f, 650, room), style.content, 650, room,
        )

        var y = ((heightDp - total(u)) / 2).coerceAtLeast(0f)
        put(big, x, y)
        put(small, x + big.width / d, y + high(big) - high(small) - lift)
        y += high(big)
        put(status, x, y)
        y += WidgetDraw.lineDp(context, 11.5f * u, 650)
        if (next.isNotEmpty() && y + 10f < heightDp) {
            put(WidgetDraw.text(context, "Next: $next", 11.5f * u, style.muted, 600, room), x, y)
            y += WidgetDraw.lineDp(context, 11.5f * u, 600)
        }
        y += 6f * u
        for (i in 0 until rows) {
            val list = lists.getJSONObject(i)
            val count = WidgetDraw.text(context, "${list.optInt("done")}/${list.optInt("total")}", 11f * u, style.muted, 650)
            val name = WidgetDraw.text(context, list.optString("name"), 11f * u, style.content, 650, room - count.width / d - 8f)
            put(name, x, y)
            put(count, x + room - count.width / d, y)
            val share = list.optInt("done").toFloat() / list.optInt("total").coerceAtLeast(1)
            meter(canvas, d, x, y + high(name) + u, room, 4f * u, share, style.content)
            y += row(u)
        }
        return bitmap
    }

    private fun meter(canvas: Canvas, d: Float, x: Float, y: Float, width: Float, h: Float, share: Float, ink: Color) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink.copy(alpha = 0.14f).toArgb() }
        fun bar(w: Float) =
            canvas.drawRoundRect(RectF(x * d, y * d, (x + w) * d, (y + h) * d), h * d / 2, h * d / 2, paint)
        bar(width)
        if (share <= 0f) return
        val filled = (width * share.coerceAtMost(1f)).coerceAtLeast(h)
        paint.color = WidgetDraw.GREEN_A
        paint.shader = LinearGradient(
            x * d, 0f, (x + filled) * d, 0f, WidgetDraw.GREEN_A, WidgetDraw.GREEN_B, Shader.TileMode.CLAMP,
        )
        bar(filled)
    }
}
