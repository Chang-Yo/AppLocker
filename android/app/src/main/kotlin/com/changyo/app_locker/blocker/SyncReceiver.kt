package com.changyo.app_locker.blocker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.changyo.app_locker.core.DeepMode

/**
 * 定时唤醒：到了某个锁定时段的开始/结束时刻，把“暂停状态”和规则对齐。
 * 进程还活着时由 GuardService 自己的定时器处理；这个接收器是进程被杀后的备份。
 */
class SyncReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_SYNC) return
        if (!DeepMode.isDeviceOwner(context)) return
        DeepMode.sync(context)
        GuardService.ensureRunning(context)
    }

    companion object {
        const val ACTION_SYNC = "com.changyo.app_locker.SYNC_DEEP_MODE"
    }
}
