package com.changyo.app_locker.blocker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 开机自启：重启后把守护服务拉起来。
 * 无障碍服务只要在系统设置里是开着的，系统开机时会自己绑定它，不需要这里处理。
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        // 深度模式：关机期间结束的锁定，开机后要把暂停着的应用恢复回来。
        com.changyo.app_locker.core.DeepMode.sync(context)
        val started = GuardService.ensureRunning(context)
        android.util.Log.i("AppLocker", "guard: boot completed, ensureRunning=$started")
    }
}
