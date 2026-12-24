package com.changyo.app_locker.blocker

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.widget.Button
import android.widget.TextView
import com.changyo.app_locker.R
import com.changyo.app_locker.core.BlockerTexts
import com.changyo.app_locker.core.LockRule
import com.changyo.app_locker.core.LockStore

/**
 * 备用拦截页：无障碍窗口层挂不上去时（极少数情况），由无障碍服务拉起，挡住被锁应用。
 *
 * 界面和拦截层复用同一份布局（blocker_overlay.xml）。它不进入最近任务，
 * 用户切走（按 Home 或切到别的应用）就自动关闭；锁定时段结束也会自动关闭，
 * 此时用户看到的就是已经解锁的应用。
 */
class BlockActivity : Activity() {

    companion object {
        /** 最近一次 onResume 的时刻（uptimeMillis）；服务用它判断拦截页是否真的显示出来了。 */
        @Volatile
        var lastResumedAtMillis: Long = 0L
            private set

        /** 拦截页此刻是否在前台挡着。服务据此决定是否需要重新拉起它。 */
        @Volatile
        var isResumed = false
            private set

        private const val EXTRA_PACKAGE_NAME = "package_name"
        private const val TICK_INTERVAL_MILLIS = 1000L
        private const val TAG = "AppLocker"

        /** 由无障碍服务调用：为某个被锁应用显示拦截页。 */
        fun start(context: Context, rule: LockRule) {
            val intent = Intent(context, BlockActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(EXTRA_PACKAGE_NAME, rule.packageName)
            context.startActivity(intent)
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var ticker: Runnable? = null
    private var rule: LockRule? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.blocker_overlay)
        findViewById<Button>(R.id.blocker_home_button).setOnClickListener { goHome() }

        val packageName = intent.getStringExtra(EXTRA_PACKAGE_NAME)
        rule = packageName?.let { LockStore.get(this).findActive(it, System.currentTimeMillis()) }
        if (rule == null) {
            // 显示前锁定已被解除/已过期，直接退出。
            finish()
            return
        }
        bind(rule!!)
    }

    override fun onResume() {
        super.onResume()
        lastResumedAtMillis = SystemClock.uptimeMillis()
        isResumed = true
        Log.i(TAG, "block activity resumed for ${rule?.packageName}")
        scheduleTick()
    }

    override fun onStop() {
        // 用户切走（Home、切到其他应用、划掉）时自动关闭，不留后台页面。
        isResumed = false
        super.onStop()
        Log.i(TAG, "block activity stopped, finishing")
        finish()
    }

    override fun onDestroy() {
        isResumed = false
        cancelTick()
        super.onDestroy()
    }

    @Deprecated("按系统返回键时回桌面，避免退回被锁应用")
    override fun onBackPressed() {
        goHome()
    }

    private fun goHome() {
        startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_HOME)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        finish()
    }

    private fun scheduleTick() {
        cancelTick()
        val tick = object : Runnable {
            override fun run() {
                val current = rule ?: return
                val now = System.currentTimeMillis()
                if (current.currentWindowEndMillis(now) <= now) {
                    finish()
                    return
                }
                findViewById<TextView>(R.id.blocker_remaining)
                    .text = BlockerTexts.remainingText(current, now)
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

    private fun bind(current: LockRule) {
        val label = current.label?.takeIf { it.isNotBlank() } ?: current.packageName
        findViewById<TextView>(R.id.blocker_title).text = "「$label」已被锁定"
        findViewById<TextView>(R.id.blocker_remaining)
            .text = BlockerTexts.remainingText(current, System.currentTimeMillis())
        findViewById<TextView>(R.id.blocker_window_info)
            .text = BlockerTexts.windowInfoText(current)
    }
}
