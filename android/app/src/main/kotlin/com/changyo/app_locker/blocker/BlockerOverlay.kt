package com.changyo.app_locker.blocker

import android.accessibilityservice.AccessibilityService
import android.graphics.PixelFormat
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.WindowMetrics
import android.widget.Button
import android.widget.TextView
import com.changyo.app_locker.R
import com.changyo.app_locker.core.BlockerTexts
import com.changyo.app_locker.core.LockRule

/**
 * 拦截层：盖在被锁应用窗口上面的无障碍窗口（TYPE_ACCESSIBILITY_OVERLAY）。
 *
 * 两个设计点决定了它“够快”：
 * - 窗口在服务连上时就建好并挂在窗口管理器上，平时全透明、不接收触摸；拦截时只是改成不透明、
 *   接收触摸，下一帧就出现。不经历“创建窗口 → 布局 → 渐入动画”这一整套（旧做法要半秒）。
 * - 这种窗口类型是无障碍服务自带的，不需要“悬浮窗”权限，系统也不会拒绝。
 *
 * 它不接受系统按键（FLAG_NOT_FOCUSABLE），但会吃掉触摸：被锁应用虽然还在下面运行，
 * 却完全无法操作。它自己每秒刷新剩余时间，锁定时段结束自动消失。
 *
 * 盖住的范围就是被锁窗口的范围（见 [coverFrame]）：全屏应用盖住整个内容区；分屏只盖它那一半，
 * 另一半照常使用；画中画、悬浮小窗只盖那个小窗口。面积太小时改用紧凑版式。
 */
class BlockerOverlay(private val service: AccessibilityService) {

    private val windowManager: WindowManager =
        service.getSystemService(WindowManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val params = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
        PixelFormat.TRANSLUCENT,
    )

    private var root: View? = null
    private var shown = false
    private var currentRule: LockRule? = null
    private var ticker: Runnable? = null
    private var onExpired: ((String) -> Unit)? = null
    private var frame: Rect? = null

    val isShowing: Boolean get() = shown

    init {
        params.windowAnimations = 0
        params.title = "AppLockerBlocker"
        // 显式“左上对齐、x/y 就是屏幕坐标”。不指定的话系统按贴底摆放：同样的 y 值窗口会往下挪，
        // 上方漏出被锁应用的一条，下方多盖住导航栏。
        params.gravity = Gravity.TOP or Gravity.LEFT
        // 窗口管理器默认会把窗口自动往下挪、避开状态栏；而 [coverFrame] 已经算好了位置，
        // 不关掉的话系统会再避让一次。
        params.setFitInsetsTypes(0)
    }

    /**
     * 把窗口建好并挂上去。挂上去之后它一直是“画好了、但全透明且不接收触摸”的状态。
     *
     * 这是为了快：窗口第一次真正上屏要创建绘图表面、上传字体贴图，实测半秒左右，这段时间
     * 被锁应用就露在屏幕上。挂上去时就把这一步做掉，拦截时只改透明度和触摸标志，下一帧就出现。
     * 全透明期间它不接收触摸（FLAG_NOT_TOUCHABLE），对屏幕上的其他应用没有任何影响。
     *
     * 失败（系统拒绝等）时返回 false，之后每次 [show] 会再试一次。
     */
    fun attach(): Boolean {
        if (root != null) return true
        val view = LayoutInflater.from(service).inflate(R.layout.blocker_overlay, null)
        view.alpha = 0f
        view.findViewById<Button>(R.id.blocker_home_button).setOnClickListener {
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
        }
        return try {
            windowManager.addView(view, params)
            root = view
            true
        } catch (error: Exception) {
            Log.w(TAG, "overlay attach failed", error)
            false
        }
    }

    /**
     * 显示拦截层，盖住被锁应用的屏幕矩形 [bounds]（null 表示还不知道位置，按整个屏幕算）。
     * [expireCallback] 在锁定时段结束时回调，参数是被解锁的包名。
     * 窗口挂不上去时返回 false，调用方改用 BlockActivity。
     */
    fun show(rule: LockRule, bounds: Rect?, expireCallback: (String) -> Unit): Boolean {
        if (root == null && !attach()) return false
        val view = root ?: return false
        // 同一个应用已经盖着时只刷新文字和位置，不重置倒计时。
        val alreadyShowing = shown && currentRule?.packageName == rule.packageName
        onExpired = expireCallback
        currentRule = rule
        bind(view, rule)
        val metrics = windowManager.maximumWindowMetrics
        val target = coverFrame(bounds ?: Rect(metrics.bounds), metrics)
        // 小窗口（画中画、悬浮窗、分屏里很窄的一条）放不下完整版式，改用紧凑版式：只留锁和剩余时间。
        val display = metrics.bounds
        val compact = target.width().toLong() * target.height() <
            display.width().toLong() * display.height() * COMPACT_AREA_FRACTION
        val pad = (if (compact) 6 else 32) * service.resources.displayMetrics.density
        view.setPadding(pad.toInt(), pad.toInt(), pad.toInt(), pad.toInt())
        view.findViewById<View>(R.id.blocker_title).visibility = if (compact) View.GONE else View.VISIBLE
        view.findViewById<View>(R.id.blocker_window_info).visibility = if (compact) View.GONE else View.VISIBLE
        view.findViewById<View>(R.id.blocker_home_button).visibility = if (compact) View.GONE else View.VISIBLE
        view.findViewById<TextView>(R.id.blocker_lock_glyph).setTextSize(
            TypedValue.COMPLEX_UNIT_SP, if (compact) 20f else 56f,
        )
        view.findViewById<TextView>(R.id.blocker_remaining).setTextSize(
            TypedValue.COMPLEX_UNIT_SP, if (compact) 12f else 20f,
        )
        if (!applyWindow(view, target, show = true)) return false
        if (!alreadyShowing) {
            // 排查用：这一行在下一轮布局绘制（也就是新的一帧画完）之后才执行。
            view.post { Log.v(TAG, "overlay first traversal done") }
            scheduleTick()
        }
        Log.v(TAG, "overlay show: alreadyShowing=$alreadyShowing bounds=$bounds frame=$target compact=$compact" +
            " bars=${metrics.windowInsets.getInsetsIgnoringVisibility(WindowInsets.Type.systemBars())}" +
            " tappable=${metrics.windowInsets.getInsets(WindowInsets.Type.tappableElement())}")
        return true
    }

    /** 隐藏拦截层并停止倒计时。窗口仍然挂着，下次显示不用重建。 */
    fun hide() {
        cancelTick()
        val view = root
        val target = frame
        if (view != null && target != null) applyWindow(view, target, show = false)
        shown = false
        currentRule = null
    }

    /** 服务断开时调用：把窗口从窗口管理器上摘掉。 */
    fun release() {
        cancelTick()
        root?.let { view -> runCatching { windowManager.removeView(view) } }
        root = null
        shown = false
        currentRule = null
        frame = null
    }

    /**
     * 把窗口摆到 [target]，并切换“显示”（不透明、接收触摸）和“隐藏”（全透明、不接收触摸）。
     * 位置和触摸标志都没变时不和窗口管理器打交道。
     */
    private fun applyWindow(view: View, target: Rect, show: Boolean): Boolean {
        val frameChanged = frame != target
        val touchable = params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE == 0
        if (frameChanged) {
            frame = Rect(target)
            params.x = target.left
            params.y = target.top
            params.width = target.width()
            params.height = target.height()
        }
        if (frameChanged || touchable != show) {
            params.flags = if (show) {
                params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE.inv()
            } else {
                params.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
            }
            try {
                windowManager.updateViewLayout(view, params)
            } catch (error: Exception) {
                Log.w(TAG, "overlay updateViewLayout failed", error)
                return false
            }
        }
        shown = show
        view.alpha = if (show) 1f else 0f
        return true
    }

    /**
     * 拦截层实际要盖住的矩形：被锁窗口自己的范围，贴着屏幕边缘的部分再按“那里有没有可点的系统区域”决定。
     *
     * - 状态栏和三键导航栏是可点的系统区域，不盖，用户随时能下拉通知栏、按返回键离开。
     * - 手势导航下屏幕最下面那一条没有可点的系统窗口，触摸会直接落到被锁应用上，
     *   所以被锁窗口贴着底边时，拦截层要一直盖到屏幕底边（从底部上滑回主页是系统级手势，盖住也不受影响）。
     *
     * 两种导航模式的区别用 tappableElement 判断：三键模式下它等于导航栏高度，手势模式下为 0
     * （在模拟器上切换两种导航模式实测过）。全屏的被锁窗口盖住的就是“屏幕去掉可点系统区域”，
     * 分屏时只盖被锁应用那一半，另一半照常使用。
     */
    private fun coverFrame(bounds: Rect, metrics: WindowMetrics): Rect {
        val metrics: WindowMetrics = windowManager.maximumWindowMetrics
        val display = metrics.bounds
        val bars = metrics.windowInsets.getInsetsIgnoringVisibility(WindowInsets.Type.systemBars())
        val tappable = metrics.windowInsets.getInsets(WindowInsets.Type.tappableElement())
        return Rect(
            if (bounds.left <= display.left + bars.left) display.left + tappable.left else bounds.left,
            if (bounds.top <= display.top + bars.top) display.top + tappable.top else bounds.top,
            if (bounds.right >= display.right - bars.right) display.right - tappable.right else bounds.right,
            if (bounds.bottom >= display.bottom - bars.bottom) display.bottom - tappable.bottom else bounds.bottom,
        )
    }

    private fun scheduleTick() {
        cancelTick()
        val tick = object : Runnable {
            override fun run() {
                val rule = currentRule ?: return
                val now = System.currentTimeMillis()
                if (rule.currentWindowEndMillis(now) <= now) {
                    val packageName = rule.packageName
                    hide()
                    onExpired?.invoke(packageName)
                    return
                }
                root?.findViewById<TextView>(R.id.blocker_remaining)
                    ?.text = BlockerTexts.remainingText(rule, now)
                handler.postDelayed(this, TICK_INTERVAL_MILLIS)
            }
        }
        ticker = tick
        handler.postDelayed(tick, TICK_INTERVAL_MILLIS)
    }

    private fun cancelTick() {
        ticker?.let { handler.removeCallbacks(it) }
        ticker = null
    }

    private fun bind(view: View, rule: LockRule) {
        val label = rule.label?.takeIf { it.isNotBlank() } ?: rule.packageName
        view.findViewById<TextView>(R.id.blocker_title).text = "「$label」已被锁定"
        view.findViewById<TextView>(R.id.blocker_remaining)
            .text = BlockerTexts.remainingText(rule, System.currentTimeMillis())
        view.findViewById<TextView>(R.id.blocker_window_info)
            .text = BlockerTexts.windowInfoText(rule)
    }

    private companion object {
        const val TICK_INTERVAL_MILLIS = 1000L
        /** 要盖住的面积不到屏幕的这个比例就用紧凑版式。 */
        const val COMPACT_AREA_FRACTION = 0.4
        const val TAG = "AppLocker"
    }
}
