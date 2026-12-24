package com.changyo.app_locker

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import com.changyo.app_locker.blocker.GuardService
import com.changyo.app_locker.channels.LockerChannels
import com.changyo.app_locker.core.ActivityStats

class MainActivity : FlutterActivity() {

    private var channels: LockerChannels? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channels = LockerChannels(this, flutterEngine.dartExecutor.binaryMessenger)
            .also { it.register() }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channels?.dispose()
        channels = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        // 界面在前台时把守护服务拉起来（条款未确认时它什么也不做）。
        // 进程被系统杀过、或服务从后台启动被拒之后，这里是恢复它最稳的时机。
        GuardService.ensureRunning(this)
        // 通知权限可能刚刚在系统弹窗里被允许：之前被藏起来的“守护中”通知要重新发一次才出现。
        GuardService.refreshNotification()
        // 打开界面也算一次存活；用户关闭匿名统计或未确认条款时不会上报。
        ActivityStats.reportAlive(this)
    }
}
