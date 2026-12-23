package com.changyo.app_locker.blocker

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import com.changyo.app_locker.MainActivity
import com.changyo.app_locker.core.LockRule
import com.changyo.app_locker.core.LockStore

/**
 * 拦截的执行者：监听前台应用切换，发现被锁应用立即拦截。
 *
 * 判定“前台应用”的方式：
 * - 窗口状态事件里，只有带活动界面类名的才代表前台应用真的切换了；
 *   窗口容器自身的显示/隐藏会发同类事件，需要排除（见 onAccessibilityEvent）；
 * - 内容和窗口变化事件可能来自后台应用，只在它与“当前前台应用”一致时才处理，
 *   用于覆盖“正在使用某个应用时锁定时段刚好开始”的情况。
 *
 * 拦截方式（按优先级）：
 * 1. 有悬浮窗权限 -> BlockerOverlay 直接盖在被锁应用上；
 * 2. 没有 -> BlockActivity 拦截页；
 * 3. 拦截页也被系统挡住（后台启动限制）-> performGlobalAction 送回桌面兜底。
 */
class AppLockAccessibilityService : AccessibilityService() {

    private enum class BlockerMode { NONE, OVERLAY, ACTIVITY }

    private val handler = Handler(Looper.getMainLooper())

    private var overlay: BlockerOverlay? = null
    private var blockedPackage: String? = null
    private var blockerMode = BlockerMode.NONE
    private var lastForegroundPackage: String? = null
    private var lastEventPackage: String? = null
    private var lastEventAtMillis = 0L

    override fun onServiceConnected() {
        super.onServiceConnected()
        runningInstance = this
        overlay = BlockerOverlay(this)
        Log.i(TAG, "service connected")
    }

    override fun onUnbind(intent: Intent?): Boolean {
        cleanup()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        cleanup()
        super.onDestroy()
    }

    override fun onInterrupt() = Unit

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val current = event ?: return
        val type = current.eventType
        if (type != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED &&
            type != AccessibilityEvent.TYPE_WINDOWS_CHANGED
        ) {
            return
        }

        val eventPackage = current.packageName?.toString()
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            Log.d(TAG, "state changed: pkg=$eventPackage cls=${current.className}")
        }

        if (eventPackage == this.packageName) {
            // 本应用自己的窗口事件不参与“前台应用”判定：拦截悬浮窗出现、消失
            // 和刷新时同样会发出 STATE_CHANGED 等窗口事件，包名也是本应用。若把
            // 它当成普通前台切换，拦截层一显示就会被自己清掉（表现为不拦截）。
            // 只有主界面/拦截页这类活动界面真正回到前台时，才清理拦截层。
            if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
                if (isOwnActivity(current)) {
                    lastForegroundPackage = this.packageName
                    clearBlocker("own-activity-foreground")
                } else {
                    Log.i(TAG, "ignore own overlay window event, cls=${current.className}")
                }
            }
            return
        }

        val packageName = if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && eventPackage != null) {
            // 只有“活动界面”的窗口状态事件代表前台应用真的变了。窗口自身的变化
            // （添加/移除/可见性）也发同一类事件，但类名是 android.widget.FrameLayout
            // 这类容器视图；被锁应用刚切到后台时，它的“窗口隐藏”事件会紧跟着新
            // 前台的事件到达，若照单全收，会把刚清掉的拦截层又弹回来（盖住自己的界面）。
            if (!isActivityWindowEvent(current) || isImePackage(eventPackage)) return
            lastForegroundPackage = eventPackage
            eventPackage
        } else {
            // 内容/窗口变化事件可能来自后台应用，只在与当前前台应用一致时才处理。
            eventPackage?.takeIf { it == lastForegroundPackage } ?: return
        }

        if (packageName == SYSTEM_UI_PACKAGE) return

        val now = SystemClock.uptimeMillis()
        if (packageName == lastEventPackage && now - lastEventAtMillis < EVENT_THROTTLE_MILLIS) {
            return
        }
        lastEventPackage = packageName
        lastEventAtMillis = now
        enforce(packageName)
    }

    /** 事件是否来自本应用的活动界面（主界面或拦截页），而不是拦截悬浮窗。 */
    private fun isOwnActivity(event: AccessibilityEvent): Boolean {
        val className = event.className?.toString() ?: return false
        return className == MainActivity::class.java.name ||
            className == BlockActivity::class.java.name
    }

    /** 窗口状态事件是否来自“活动界面”，而不是窗口容器自身的变化。 */
    private fun isActivityWindowEvent(event: AccessibilityEvent): Boolean {
        val className = event.className?.toString() ?: return false
        return !className.startsWith("android.widget.")
    }

    /** 包名是否为当前输入法：输入法窗口的出现/消失也会发窗口状态事件。 */
    private fun isImePackage(packageName: String): Boolean {
        val currentIme = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.DEFAULT_INPUT_METHOD,
        ) ?: return false
        return ComponentName.unflattenFromString(currentIme)?.packageName == packageName
    }

    private fun enforce(packageName: String) {
        val nowMillis = System.currentTimeMillis()
        val rule = LockStore.get(this).findActive(packageName, nowMillis)
        if (rule == null) {
            if (blockedPackage != null) clearBlocker("no-active-rule")
            return
        }

        val sameTarget = blockedPackage == packageName
        when {
            sameTarget && blockerMode == BlockerMode.ACTIVITY -> {
                // 拦截页可能已被用户划掉，再次回到被锁应用时重新拉起
                // （singleInstance，重复启动只会走 onNewIntent，不会闪烁）。
                BlockActivity.start(this, rule)
            }

            sameTarget && blockerMode == BlockerMode.OVERLAY -> {
                // 拦截层已显示，刷新剩余时间即可。
                overlay?.show(rule, ::onBlockerExpired)
            }

            else -> {
                clearBlocker("switch-target")
                blockedPackage = packageName
                Log.i(TAG, "block $packageName (${rule.label})")
                showBlocker(rule)
            }
        }
    }

    private fun showBlocker(rule: LockRule) {
        if (Settings.canDrawOverlays(this)) {
            overlay?.show(rule, ::onBlockerExpired)
            if (overlay?.isShowing == true) {
                blockerMode = BlockerMode.OVERLAY
                Log.i(TAG, "use overlay for ${rule.packageName}")
                return
            }
            // 悬浮窗被系统拒绝，退回拦截页。
            Log.w(TAG, "overlay show failed, fall back to activity")
        }
        blockerMode = BlockerMode.ACTIVITY
        launchActivityBlocker(rule)
    }

    private fun launchActivityBlocker(rule: LockRule) {
        val launchedAt = SystemClock.uptimeMillis()
        val packageName = rule.packageName
        BlockActivity.start(this, rule)
        handler.postDelayed({
            // 拦截页如果在 700ms 内没有真的显示出来（后台启动被系统拦截），
            // 直接把用户送回桌面，保证“打不开”这个承诺不落空。
            if (blockedPackage == packageName && BlockActivity.lastResumedAtMillis < launchedAt) {
                Log.w(TAG, "block activity not visible, go home")
                performGlobalAction(GLOBAL_ACTION_HOME)
            }
        }, ACTIVITY_LAUNCH_VERIFY_DELAY_MILLIS)
    }

    private fun onBlockerExpired(packageName: String) {
        if (blockedPackage == packageName) clearBlocker("window-expired")
    }

    /** 清掉当前拦截层。[reason] 只用于日志，便于排查“拦截层为什么消失”。 */
    private fun clearBlocker(reason: String) {
        if (blockedPackage != null) {
            Log.i(TAG, "clearBlocker($reason): blocked=$blockedPackage mode=$blockerMode")
        }
        blockedPackage = null
        blockerMode = BlockerMode.NONE
        overlay?.hide()
    }

    private fun cleanup() {
        Log.i(TAG, "cleanup: service disconnected")
        runningInstance = null
        clearBlocker("service-gone")
        overlay = null
        lastForegroundPackage = null
    }

    companion object {
        private const val TAG = "AppLocker"
        private const val SYSTEM_UI_PACKAGE = "com.android.systemui"
        private const val EVENT_THROTTLE_MILLIS = 350L
        private const val ACTIVITY_LAUNCH_VERIFY_DELAY_MILLIS = 700L

        @Volatile
        private var runningInstance: AppLockAccessibilityService? = null

        /** 服务是否正在运行（比查询系统设置更直接的状态来源）。 */
        fun isConnected(): Boolean = runningInstance != null
    }
}
