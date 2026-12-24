package com.changyo.app_locker.blocker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.changyo.app_locker.core.DeepMode

/**
 * 深度模式的退路：让电脑上的一条 adb 命令也能退出深度模式，不用经过 AppLocker 的界面。
 *
 * 场景：AppLocker 是设备所有者，被锁应用都由系统暂停着。这时 AppLocker 自己出了问题打不开，
 * 界面里的“退出深度模式”按不到，被暂停的应用就会一直暂停。电脑上执行：
 *
 *     adb shell am broadcast -a com.changyo.app_locker.LEAVE_DEEP_MODE \
 *         -n com.changyo.app_locker/.blocker.LeaveDeepModeReceiver
 *
 * 它做的事和界面里的按钮完全一样（[DeepMode.leave]）：恢复所有被暂停的应用、放弃设备所有者、
 * 停用设备管理器。它只用到原生代码，不依赖 Flutter 界面。
 * 界面里的按钮只在没有任何没到期的锁定时才点得到，所以锁定期间要退出深度模式，只有这条命令。
 * 命令不删除锁定规则：还在的规则之后由无障碍服务拦截。
 *
 * 安全性：接收器是导出的，但清单里给它限定了 android.permission.MANAGE_DEVICE_ADMINS，
 * 这个权限只有系统本身和 adb shell 持有，手机上的普通应用拿不到，所以不能用它偷偷解锁。
 * 能用 adb 的人本来就能停用无障碍服务、卸载 AppLocker，这里没有新增任何风险。
 */
class LeaveDeepModeReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_LEAVE_DEEP_MODE) return
        val ok = DeepMode.leave(context)
        Log.i(TAG, "leave deep mode from adb command: ok=$ok")
    }

    companion object {
        const val ACTION_LEAVE_DEEP_MODE = "com.changyo.app_locker.LEAVE_DEEP_MODE"
        private const val TAG = "AppLocker"
    }
}
