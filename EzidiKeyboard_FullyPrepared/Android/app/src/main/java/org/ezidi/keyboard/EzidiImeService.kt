package org.ezidi.keyboard

import android.inputmethodservice.InputMethodService
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.MotionEvent
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.TextView
import android.view.inputmethod.EditorInfo

class EzidiImeService : InputMethodService() {
    private val rows = listOf(
        listOf("𐺜","𐺤","𐺦","𐺍","𐺄","𐺨","𐺣","𐺥","𐺣𐺣","𐺉","𐺂"),
        listOf("𐺀","𐺑","𐺋","𐺟","𐺧","𐺐","𐺝","𐺠","𐺒","𐺕","𐺏"),
        listOf("𐺊","𐺆","𐺇","𐺚","𐺁","𐺢","𐺡","𐺘","𐺗","𐺱")
    )
    private val alternates = listOf("𐺃","𐺈","𐺎","𐺙","𐺛","𐺞","𐺰","𐺩","𐺅","𐺌","𐺓","𐺔","𐺖")
    private val marks = listOf("𐺫","𐺬","𐺭")
    private val punctuation = listOf(",", "!", "?", ".", ":", "-", "/")
    private var popup: PopupWindow? = null

    override fun onCreateInputView(): View {
        val board = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(3, 5, 3, 5)
            setBackgroundColor(Color.rgb(211, 216, 224))
        }
        rows.forEachIndexed { index, chars ->
            val line = row()
            chars.forEach { ch ->
                val key = key(ch, 20f)
                key.setOnClickListener { commit(ch) }
                key.setOnLongClickListener { showChoices(alternates); true }
                line.addView(key, weight())
            }
            board.addView(line, rowHeight())
        }

        val bottom = row()
        addKey(bottom, "123", 14f, 0.9f) { showChoices(listOf("1","2","3","4","5","6","7","8","9","0","@","#","$","%","&","-","+","(",")","/")) }
        addKey(bottom, "☺", 18f, 0.8f) { showChoices(listOf("😀","😂","🥰","😍","😊","😭","🙏","👏","👍","❤️","🔥","🎉")) }
        val punctuationKey = key("!?.", 14f)
        punctuationKey.setOnClickListener { commit(",") }
        punctuationKey.setOnLongClickListener { showChoices(punctuation); true }
        bottom.addView(punctuationKey, weight(1.0f))
        val space = key("space", 14f)
        space.setOnClickListener {
            val before = currentInputConnection?.getTextBeforeCursor(1, 0)?.toString()
            if (before == ",") {
                currentInputConnection?.deleteSurroundingText(1, 0)
                commit(". ")
            } else commit(" ")
        }
        bottom.addView(space, weight(2.6f))
        marks.forEach { mark -> addKey(bottom, mark, 17f, 0.75f) { commit(mark) } }
        addKey(bottom, "⌫", 18f, 0.9f) { currentInputConnection?.deleteSurroundingText(1, 0) }
        addKey(bottom, "↵", 18f, 0.9f) { sendEnter() }
        board.addView(bottom, rowHeight())
        return board
    }

    private fun row() = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER
    }

    private fun rowHeight() = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 49.dp()).apply {
        bottomMargin = 4.dp()
    }

    private fun weight(w: Float = 1f) = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, w).apply {
        marginStart = 2.dp(); marginEnd = 2.dp()
    }

    private fun Int.dp(): Int = (this * resources.displayMetrics.density).toInt()

    private fun key(label: String, size: Float): TextView = TextView(this).apply {
        text = label
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(Color.rgb(30, 33, 39))
        typeface = Typeface.DEFAULT
        background = GradientDrawable().apply {
            setColor(Color.WHITE)
            cornerRadius = 6.dp().toFloat()
        }
        isClickable = true
        isFocusable = true
    }

    private fun addKey(line: LinearLayout, label: String, size: Float, w: Float, action: () -> Unit) {
        val v = key(label, size)
        v.setOnClickListener { action() }
        line.addView(v, weight(w))
    }

    private fun commit(value: String) {
        currentInputConnection?.commitText(value, 1)
    }

    private fun showChoices(values: List<String>) {
        popup?.dismiss()
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(4.dp(), 4.dp(), 4.dp(), 4.dp())
            setBackgroundColor(Color.WHITE)
        }
        values.forEach { value ->
            val item = key(value, 20f)
            item.setOnClickListener { commit(value); popup?.dismiss() }
            content.addView(item, LinearLayout.LayoutParams(44.dp(), 46.dp()).apply { marginEnd = 3.dp() })
        }
        popup = PopupWindow(content, ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, true).apply {
            elevation = 8.dp().toFloat()
            showAtLocation(window?.window?.decorView, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL, 0, 58.dp())
        }
    }

    private fun sendEnter() {
        val action = currentInputEditorInfo?.imeOptions?.and(EditorInfo.IME_MASK_ACTION) ?: EditorInfo.IME_ACTION_NONE
        if (action != EditorInfo.IME_ACTION_NONE && action != EditorInfo.IME_ACTION_UNSPECIFIED) {
            currentInputConnection?.performEditorAction(action)
        } else {
            currentInputConnection?.commitText("\n", 1)
        }
    }
}
