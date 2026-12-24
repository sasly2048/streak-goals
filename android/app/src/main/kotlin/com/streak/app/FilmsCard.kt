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
                .put(JSONObject().put("name", "Letterboxd Top 500").put("done", 125).put("total", 500)),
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
        val ring = minOf(inner, if (wide) widthDp * 0.32f else widthDp - PAD * 2).coerceIn(40f, 130f)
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
        val big = WidgetDraw.text(context, done, 28f, style.content, 800, room)
        val of = " / ${data.optInt("total")} films"
        val left = room - big.width / d
        val ofSize = WidgetDraw.fit(context, of, 14f, 10f, 700, left)
        val lift = WidgetDraw.descentDp(context, 28f, 800) - WidgetDraw.descentDp(context, ofSize, 700)
        val small = WidgetDraw.text(context, of, ofSize, style.muted, 700, left)

        val status = WidgetDraw.text(context, data.optString("status"), 11.5f, style.content, 650, room)
        val next = data.optString("next").takeIf { it.isNotEmpty() }
            ?.let { WidgetDraw.text(context, "Next: $it", 11.5f, style.muted, 600, room) }

        val head = high(big) + high(status)
        val lists = data.optJSONArray("lists") ?: JSONArray()
        val row = high(WidgetDraw.text(context, "0", 11f, style.content, 650)) + 9f
        val showNext = next != null && head + high(next) <= inner
        val used = head + if (showNext) high(next!!) else 0f
        val rows = ((inner - used - 6f) / row).toInt().coerceIn(0, lists.length())
        var y = (heightDp - used - if (rows > 0) 6f + rows * row - 4f else 0f) / 2

        put(big, x, y)
        put(small, x + big.width / d, y + high(big) - high(small) - lift)
        y += high(big)
        put(status, x, y)
        y += high(status)
        if (showNext) {
            put(next!!, x, y)
            y += high(next)
        }
        y += 6f
        for (i in 0 until rows) {
            val list = lists.getJSONObject(i)
            val count = WidgetDraw.text(context, "${list.optInt("done")}/${list.optInt("total")}", 11f, style.muted, 650)
            val name = WidgetDraw.text(context, list.optString("name"), 11f, style.content, 650, room - count.width / d - 8f)
            put(name, x, y)
            put(count, x + room - count.width / d, y)
            val share = list.optInt("done").toFloat() / list.optInt("total").coerceAtLeast(1)
            meter(canvas, d, x, y + high(name) + 1f, room, share, style.content)
            y += row
        }
        return bitmap
    }

    private fun meter(canvas: Canvas, d: Float, x: Float, y: Float, width: Float, share: Float, ink: Color) {
        val h = 4f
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
