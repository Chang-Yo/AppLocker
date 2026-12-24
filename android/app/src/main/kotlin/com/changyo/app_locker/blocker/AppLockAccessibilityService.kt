package com.changyo.app_locker.blocker

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityWindowInfo
import com.changyo.app_locker.core.ActivityStats
import com.changyo.app_locker.core.LockRule
import com.changyo.app_locker.core.LockStore

/**
 * 拦截的执行者：盯着屏幕上有哪些窗口可见，发现被锁应用的窗口就把它盖住。
 *
 * 判定不靠“上一次前台是谁”这类推断，而是每次都看实际的窗口列表（[getWindows]，
 * 需要配置里的 flagRetrieveInteractiveWindows 和 canRetrieveWindowContent）：
 * 只要有被锁应用的窗口可见，就在它的位置上盖拦截层；一个都没有，才撤掉。
 * 多任务界面、分屏、画中画、悬浮小窗因此走同一套判断——
 * 从多任务界面点回被锁应用时，它的窗口重新可见，拦截层立刻回来。
 *
 * 触发重新判断的时机：窗口状态变化、窗口列表变化、规则变化、锁定时段的开始/结束、
 * 定时心跳。
 *
 * 拦截方式（按优先级）：
 * 1. BlockerOverlay：常驻的无障碍窗口层，下一帧就出现；
 * 2. 挂不上去 -> BlockActivity 拦截页；
 * 3. 拦截页也被系统挡住（后台启动限制）-> performGlobalAction 送回桌面兜底。
 */
class AppLockAccessibilityService : AccessibilityService() {

    private enum class BlockerMode { NONE, OVERLAY, ACTIVITY }

    private val handler = Handler(Looper.getMainLooper())

    // 必须懒加载：属性初始化发生在系统把 context 交给 Service 之前，那时 getSystemService 会空指针崩溃。
    private val windowManager: WindowManager by lazy { getSystemService(WindowManager::class.java) }

    private var overlay: BlockerOverlay? = null
    private var blockedPackage: String? = null
    private var blockerMode = BlockerMode.NONE

    private var lastEvaluateAtUptime = 0L
    private var evaluatePosted = false

    /** 最近发来窗口事件的被锁应用，以及这份“疑似”保留到什么时候（开机计时的毫秒数）。 */
    private var suspectPackage: String? = null
    private var suspectUntilUptime = 0L

    /** 最近一次窗口状态事件来自哪个应用（不含我们自己）。 */
    private var lastStatePackage: String? = null

    private val rulesChanged: () -> Unit = { onRulesChanged() }
    private val evaluateTask = Runnable {
        evaluatePosted = false
        evaluate("event")
    }
    private val timeCheck = Runnable {
        evaluate("time-check")
        scheduleTimeCheck()
    }
    private val heartbeat = object : Runnable {
        override fun run() {
            evaluate("heartbeat")
            handler.postDelayed(this, HEARTBEAT_MILLIS)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        runningInstance = this
        overlay = BlockerOverlay(this)
        LockStore.get(this).addListener(rulesChanged)
        handler.postDelayed(heartbeat, HEARTBEAT_MILLIS)
        scheduleTimeCheck()
        GuardService.ensureRunning(this)
        GuardService.refreshNotification()
        // 进程或服务重连时，被锁应用可能已经在前台：立刻判断一次，不等 15 秒心跳。
        evaluate("service-connected")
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
            type != AccessibilityEvent.TYPE_WINDOWS_CHANGED
        ) {
            return
        }
        if (VERBOSE || type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            Log.d(TAG, "event ${if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) "state" else "windows"}" +
                ": pkg=${current.packageName} cls=${current.className} changes=${current.contentChangeTypes}")
        }
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            val packageName = current.packageName?.toString()
            // 我们自己的拦截层产生的事件不参与“最近谁在前台”的判断，否则拦截层一出现就把自己的依据清掉。
            if (packageName != null && packageName != getPackageName()) {
                lastStatePackage = packageName
                if (LockStore.get(this).findActive(packageName, System.currentTimeMillis()) != null) {
                    // 被锁应用的窗口事件一到就先拦。事件本身带着包名，比窗口列表早到几百毫秒
                    // （列表要等启动动画走完才把窗口算进去），等列表的话应用已经露出来了。
                    // 这里不等事件合并、立刻判断：每省一帧，被锁应用就少露一帧。
                    suspectPackage = packageName
                    suspectUntilUptime = SystemClock.uptimeMillis() + SUSPECT_HOLD_MILLIS
                    handler.removeCallbacks(evaluateTask)
                    evaluatePosted = false
                    evaluate("event")
                    return
                }
            }
        }
        requestEvaluate()
    }

    /** 合并短时间内的连续事件：评估之间至少间隔 [MIN_EVALUATE_INTERVAL_MILLIS]，且最多排一个。 */
    private fun requestEvaluate() {
        if (evaluatePosted) return
        evaluatePosted = true
        val sinceLast = SystemClock.uptimeMillis() - lastEvaluateAtUptime
        handler.postDelayed(evaluateTask, (MIN_EVALUATE_INTERVAL_MILLIS - sinceLast).coerceAtLeast(0L))
    }

    /**
     * 屏幕上可见的被锁窗口（取最大的那个）：[0] 是它的规则，[1] 是它在屏幕以内的矩形；
     * 还不知道位置（只有窗口事件、窗口列表里还没有它）时 [1] 为 null，按铺满处理。
     * 顺带把可见的普通应用窗口都属于哪些包记进 [appPackages]（判断“疑似”时要用）。
     */
    private fun findVisibleLockedWindow(
        nowMillis: Long,
        appPackages: MutableSet<String>,
    ): Pair<LockRule, Rect?>? {
        val store = LockStore.get(this)
        val displayBounds = windowManager.maximumWindowMetrics.bounds
        var best: Pair<LockRule, Rect?>? = null
        var bestArea = 0L
        val visible = runCatching { windows }.getOrDefault(emptyList())
        for (window in visible) {
            // getWindows() 给出的本来就是屏幕上可见的窗口，这里只排除输入法、系统窗口和我们自己的拦截层。
            if (window.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
            val packageName = window.root?.packageName?.toString() ?: continue
            appPackages.add(packageName)
            val rule = store.findActive(packageName, nowMillis) ?: continue
            val bounds = Rect().also { window.getBoundsInScreen(it) }
            // 分屏时窗口可能大半在屏幕外面（上面那一半被拖得很矮）。只算它在屏幕以内的部分；
            // 完全不在屏幕上的不算可见，否则拦截层会算出负的高度。
            if (!bounds.intersect(displayBounds)) continue
            val area = bounds.width().toLong() * bounds.height()
            if (area <= bestArea) continue
            bestArea = area
            best = rule to bounds
        }
        return best
    }

    /** 重新判断一次：屏幕上有被锁窗口就盖住，没有就撤掉。 */
    private fun evaluate(reason: String) {
        lastEvaluateAtUptime = SystemClock.uptimeMillis()
        if (BlockActivity.isResumed) return
        val now = System.currentTimeMillis()
        val appPackages = mutableSetOf<String>()
        val target = findVisibleLockedWindow(now, appPackages) ?: suspectedWindow(now, appPackages)
        if (VERBOSE) Log.v(TAG, "evaluate[$reason] locked=${target?.first?.packageName ?: "none"} windows=${describeWindows()}")
        if (target == null) {
            clearBlocker(reason)
            return
        }
        val (rule, bounds) = target
        val o = overlay
        if (o != null && o.show(rule, bounds, ::onBlockerExpired)) {
            if (blockedPackage != rule.packageName || blockerMode != BlockerMode.OVERLAY) {
                Log.i(TAG, "block ${rule.packageName} (${rule.label}) [$reason]")
                ActivityStats.reportActive(this)
            }
            blockedPackage = rule.packageName
            blockerMode = BlockerMode.OVERLAY
            return
        }
        Log.i(TAG, "block ${rule.packageName} (${rule.label}) with activity [$reason]")
        if (blockedPackage != rule.packageName || blockerMode != BlockerMode.ACTIVITY) {
            ActivityStats.reportActive(this)
        }
        blockedPackage = rule.packageName
        blockerMode = BlockerMode.ACTIVITY
        launchActivityBlocker(rule)
    }

    /**
     * 窗口列表里还没有被锁窗口，但它的窗口事件刚刚到过：先按“铺满内容区”盖住，等列表跟上来确认。
     *
     * 典型场景是冷启动：被锁应用的窗口一出现（此时屏幕上是它的启动画面）事件就来了，但窗口要等
     * 它画出第一帧才会进列表，中间可能隔几秒。这段时间必须一直盖着，否则会露出启动画面、拦截层闪一下。
     *
     * 两种情况立刻不算：用户已经切走（桌面或别的应用发了窗口事件），或者屏幕上已经是别的应用的窗口。
     * 事件之后 [SUSPECT_HOLD_MILLIS] 内都算；过了还没有窗口出现在列表里，下一次判断就撤掉。
     */
    private fun suspectedWindow(nowMillis: Long, appPackages: Set<String>): Pair<LockRule, Rect?>? {
        val packageName = suspectPackage ?: return null
        if (packageName != lastStatePackage) return null
        if (SystemClock.uptimeMillis() > suspectUntilUptime) return null
        if (appPackages.isNotEmpty() && packageName !in appPackages) return null
        val rule = LockStore.get(this).findActive(packageName, nowMillis) ?: return null
        return rule to null
    }

    /** 调试用：屏幕上每个可见窗口的类型、包名和矩形。 */
    private fun describeWindows(): String {
        val visible = runCatching { windows }.getOrDefault(emptyList())
        return visible.joinToString(prefix = "[", postfix = "]") { window ->
            val bounds = Rect().also { window.getBoundsInScreen(it) }
            "t${window.type}:${window.root?.packageName ?: "-"}/$bounds"
        }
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
        if (blockedPackage == packageName) evaluate("window-expired")
    }

    private fun onRulesChanged() {
        scheduleTimeCheck()
        evaluate("rules-changed")
    }

    /**
     * 在最近的“锁定开始 / 结束”时刻安排一次检查：用户正停留在某个应用里时，
     * 锁定时段到点不会产生任何窗口事件，只有靠这里主动判断。
     */
    private fun scheduleTimeCheck() {
        handler.removeCallbacks(timeCheck)
        val now = System.currentTimeMillis()
        val next = LockStore.get(this).nextBoundaryMillis(now)
        if (next <= 0L) return
        handler.postDelayed(timeCheck, (next - now + TIME_CHECK_SLACK_MILLIS).coerceAtLeast(1L))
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
        LockStore.get(this).removeListener(rulesChanged)
        handler.removeCallbacksAndMessages(null)
        clearBlocker("service-gone")
        overlay?.release()
        overlay = null
        GuardService.refreshNotification()
    }

    companion object {
        private const val TAG = "AppLocker"
        private const val MIN_EVALUATE_INTERVAL_MILLIS = 60L
        private const val HEARTBEAT_MILLIS = 15_000L
        private const val TIME_CHECK_SLACK_MILLIS = 250L
        private const val ACTIVITY_LAUNCH_VERIFY_DELAY_MILLIS = 700L

        /**
         * 被锁应用的窗口事件到了之后，“疑似它正在出现”最多保留多久。冷启动从窗口事件到画出第一帧
         * 实测 2–3 秒；期间如果用户切走或别的应用窗口上屏，会提前作废。
         */
        private const val SUSPECT_HOLD_MILLIS = 5000L

        /**
         * 详细日志默认关闭。排查“为什么没拦住 / 为什么慢”时不用重新编译，用 adb 打开即可：
         * `adb shell setprop log.tag.AppLocker VERBOSE`。
         * 关掉用 `adb shell setprop log.tag.AppLocker INFO`（系统的默认级别）：不要设成 ERROR，
         * 那样连“拦了谁 / 为什么撤掉拦截层”这些默认就有的日志也一起关了。
         */
        private val VERBOSE: Boolean get() = Log.isLoggable(TAG, Log.VERBOSE)

        @Volatile
        private var runningInstance: AppLockAccessibilityService? = null

        /** 服务是否正在运行（比查询系统设置更直接的状态来源）。 */
        fun isConnected(): Boolean = runningInstance != null
    }
}
