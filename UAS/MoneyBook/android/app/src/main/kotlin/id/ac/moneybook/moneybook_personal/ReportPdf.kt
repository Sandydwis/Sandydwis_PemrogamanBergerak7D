package id.ac.moneybook.moneybook_personal

import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.StaticLayout
import android.text.TextPaint
import io.flutter.plugin.common.MethodCall
import java.io.OutputStream

internal class ReportPdf(
    private val title: String,
    private val period: String,
    private val totals: List<String>,
    private val categoryTitle: String,
    private val categories: List<String>,
    private val headings: List<String>,
    private val rows: List<List<String>>,
) {
    private data class TableRow(val cells: List<StaticLayout>, val height: Int)

    fun write(output: OutputStream) {
        val widths = intArrayOf(75, 83, 100, 105, 105, 145, 169)
        val textColor = Color.rgb(44, 33, 19)
        val headingPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.DEFAULT_BOLD
            textSize = 9f
            color = textColor
        }
        val cellPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.DEFAULT
            textSize = 9f
            color = textColor
        }
        val decoration = Paint(Paint.ANTI_ALIAS_FLAG)

        fun layout(values: List<String>, paint: TextPaint): TableRow {
            val cells = values.mapIndexed { column, value ->
                val text = value.replace(Regex("[\\r\\n\\t]+"), " ")
                StaticLayout.Builder.obtain(text, 0, text.length, paint, widths[column] - 12)
                    .setIncludePad(false)
                    .build()
            }
            return TableRow(cells, maxOf(18, cells.maxOf { it.height } + 8))
        }

        val header = layout(headings, headingPaint)
        val categoryRows = (categories.size + 2) / 3
        val headerTop = if (categories.isEmpty()) 121 else 141 + categoryRows * 14
        val bodyTop = headerTop + header.height
        val bodyBottom = 548
        val pageRows = mutableListOf(mutableListOf<TableRow>())
        var used = bodyTop
        for (values in rows) {
            val row = layout(values, cellPaint)
            if (used + row.height > bodyBottom && pageRows.last().isNotEmpty()) {
                pageRows.add(mutableListOf())
                used = bodyTop
            }
            pageRows.last().add(row)
            used += row.height
        }

        val document = PdfDocument()
        try {
            for ((index, batch) in pageRows.withIndex()) {
                val page = document.startPage(PdfDocument.PageInfo.Builder(842, 595, index + 1).create())
                val canvas = page.canvas

                fun drawRow(row: TableRow, top: Int, background: Int?) {
                    if (background != null) {
                        decoration.color = background
                        canvas.drawRect(28f, top.toFloat(), 814f, (top + row.height).toFloat(), decoration)
                    }
                    var left = 34f
                    for ((column, cell) in row.cells.withIndex()) {
                        canvas.save()
                        canvas.translate(left, top + 4f)
                        cell.draw(canvas)
                        canvas.restore()
                        left += widths[column]
                    }
                }

                decoration.color = textColor
                decoration.typeface = Typeface.DEFAULT_BOLD
                decoration.textSize = 22f
                canvas.drawText(title, 34f, 52f, decoration)
                decoration.typeface = Typeface.DEFAULT
                decoration.textSize = 11f
                canvas.drawText(period, 34f, 73f, decoration)
                totals.forEachIndexed { slot, total ->
                    canvas.drawText(total, 34f + 252f * slot, 101f, decoration)
                }
                if (categories.isNotEmpty()) {
                    decoration.typeface = Typeface.DEFAULT_BOLD
                    decoration.textSize = 10f
                    canvas.drawText(categoryTitle, 34f, 123f, decoration)
                    decoration.typeface = Typeface.DEFAULT
                    decoration.textSize = 9f
                    categories.forEachIndexed { slot, total ->
                        canvas.drawText(total, 34f + 252f * (slot % 3), 140f + 14f * (slot / 3), decoration)
                    }
                }
                drawRow(header, headerTop, Color.rgb(244, 226, 181))
                var top = bodyTop
                batch.forEachIndexed { rowIndex, row ->
                    drawRow(row, top, if (rowIndex % 2 == 1) Color.rgb(249, 246, 239) else null)
                    top += row.height
                }
                decoration.textSize = 9f
                decoration.color = Color.DKGRAY
                canvas.drawText("${index + 1} / ${pageRows.size}", 34f, 567f, decoration)
                document.finishPage(page)
            }
            document.writeTo(output)
        } finally {
            document.close()
        }
    }

    companion object {
        fun from(call: MethodCall): ReportPdf? {
            val title = call.argument<String>("title") ?: return null
            val period = call.argument<String>("period") ?: return null
            val totals = call.argument<List<String>>("totals") ?: return null
            val categoryTitle = call.argument<String>("categoryTitle") ?: return null
            val categories = call.argument<List<String>>("categories") ?: return null
            val headings = call.argument<List<String>>("headings") ?: return null
            val rows = call.argument<List<List<String>>>("rows") ?: return null
            if (totals.size != 3 || headings.size != 7 || rows.any { it.size != 7 }) return null
            return ReportPdf(title, period, totals, categoryTitle, categories, headings, rows)
        }
    }
}
