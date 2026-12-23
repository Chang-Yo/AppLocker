package com.changyo.app_locker.blocker

import android.accessibilityservice.AccessibilityService
import android.graphics.PixelFormat
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import com.changyo.app_locker.R
import com.changyo.app_locker.core.BlockerTexts
import com.changyo.app_locker.core.LockRule

/**
 * 全屏拦截层：一个覆盖在被锁应用上的悬浮窗。
 *
 * 悬浮窗不接受系统按键（FLAG_NOT_FOCUSABLE），但会吃掉触摸，所以被锁应用
 * 虽然还在下面运行，却完全无法操作；它自己每秒刷新剩余时间，锁定时段结束
 * 自动消失。没有悬浮窗权限时由 BlockActivity 顶上。
 */
class BlockerOverlay(private val service: AccessibilityService) {

    private val windowManager: WindowManager =
        service.getSystemService(WindowManager::class.java)
    private val handler = Handler(Looper.getMainLooper())

    private var root: View? = null
    private var currentRule: LockRule? = null
    private var ticker: Runnable? = null
    private var onExpired: ((String) -> Unit)? = null

    val isShowing: Boolean get() = root != null

    /**
     * 显示（或刷新）拦截层。[expireCallback] 在锁定时段结束时回调，
     * 参数是被解锁的包名。
     */
    fun show(rule: LockRule, expireCallback: (String) -> Unit) {
        onExpired = expireCallback
        currentRule = rule
        val existing = root
        if (existing != null && existing.isAttachedToWindow) {
            bind(existing, rule)
            return
        }
        if (existing != null) {
            // 视图已不在窗口上（被系统移除等），按重新显示处理。
            cancelTick()
            root = null
        }
        val view = LayoutInflater.from(service).inflate(R.layout.blocker_overlay, null)
        view.findViewById<Button>(R.id.blocker_home_button).setOnClickListener {
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        )
        val added = runCatching { windowManager.addView(view, params) }
        if (added.isFailure) {
            // 悬浮窗被系统拒绝（权限被回收等），调用方会退回拦截页方案。
            Log.w(TAG, "overlay addView failed", added.exceptionOrNull())
            return
        }
        root = view
        bind(view, rule)
        scheduleTick()
    }

    /** 隐藏拦截层并停止倒计时。 */
    fun hide() {
        cancelTick()
        root?.let { view -> runCatching { windowManager.removeView(view) } }
        root = null
        currentRule = null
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
        const val TAG = "AppLocker"
    }
}
