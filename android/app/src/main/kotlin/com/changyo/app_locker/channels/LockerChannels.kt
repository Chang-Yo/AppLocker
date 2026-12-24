package com.changyo.app_locker.channels

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.changyo.app_locker.apps.InstalledAppsRepository
import com.changyo.app_locker.blocker.GuardService
import com.changyo.app_locker.core.ActivityStats
import com.changyo.app_locker.core.AppUpdates
import com.changyo.app_locker.core.DeepMode
import com.changyo.app_locker.core.LockRule
import com.changyo.app_locker.core.LockStore
import com.changyo.app_locker.core.Permissions
import com.changyo.app_locker.core.Terms

/**
 * Flutter 与原生之间的全部通道。通道名和方法名与 Dart 侧
 * lib/src/data/platform/locker_api.dart 保持一致。
 */
class LockerChannels(
    private val activity: Activity,
    private val messenger: BinaryMessenger,
) {

    private val lockStore = LockStore.get(activity)
    private val installedApps = InstalledAppsRepository(activity)

    private var eventSink: EventChannel.EventSink? = null
    private var packageReceiver: BroadcastReceiver? = null

    fun register() {
        MethodChannel(messenger, CHANNEL_LOCKS).setMethodCallHandler(::handleLocksCall)
        MethodChannel(messenger, CHANNEL_APPS).setMethodCallHandler(::handleAppsCall)
        MethodChannel(messenger, CHANNEL_PERMISSIONS).setMethodCallHandler(::handlePermissionsCall)
        MethodChannel(messenger, CHANNEL_TERMS).setMethodCallHandler(::handleTermsCall)
        MethodChannel(messenger, CHANNEL_UPDATES).setMethodCallHandler(::handleUpdatesCall)
        EventChannel(messenger, CHANNEL_EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                eventSink = events
                registerPackageReceiver()
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
                unregisterPackageReceiver()
            }
        })
    }

    /** Flutter 引擎销毁时调用，释放动态注册的广播接收器。 */
    fun dispose() {
        eventSink = null
        unregisterPackageReceiver()
    }

    // ---- app_locker/locks ----

    private fun handleLocksCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            when (call.method) {
                "getLocks" -> {
                    val now = System.currentTimeMillis()
                    result.success(lockStore.all(now).map { it.toDartMap(now) })
                }

                "setLock" -> {
                    val raw = call.arguments as? Map<*, *>
                    val rule = raw?.let(LockRule::fromDartMap)
                    if (rule == null) {
                        result.error(ERROR_BAD_ARGS, "锁定参数不完整", null)
                        return
                    }
                    val now = System.currentTimeMillis()
                    val problem = LockRule.validate(rule, now)
                    if (problem != null) {
                        result.error(ERROR_INVALID_RULE, problem, null)
                        return
                    }
                    // 已有的规则不会被覆盖：这个应用还锁着（或者每日重复、不会到期）时，这里直接拒绝。
                    val saved = lockStore.add(
                        rule.copy(createdAtMillis = rule.createdAtMillis.takeIf { it > 0 } ?: now),
                    )
                    if (saved == null) {
                        result.error(ERROR_ALREADY_LOCKED, ALREADY_LOCKED_MESSAGE, null)
                        return
                    }
                    result.success(saved.toDartMap(now))
                }

                // 这里没有“removeLock”：规则一经确认就只能等它到期或卸载 AppLocker，原生侧不提供删除接口。
                else -> result.notImplemented()
            }
        }.onFailure { error ->
            result.error(ERROR_INTERNAL, error.message ?: error.toString(), null)
        }
    }

    // ---- app_locker/apps ----

    private fun handleAppsCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            when (call.method) {
                "listApps" -> result.success(installedApps.listLaunchableApps())

                "getIcon" -> {
                    val packageName = call.argument<String>("packageName")
                    result.success(packageName?.let { installedApps.iconPng(it) })
                }

                else -> result.notImplemented()
            }
        }.onFailure { error ->
            result.error(ERROR_INTERNAL, error.message ?: error.toString(), null)
        }
    }

    // ---- app_locker/permissions ----

    private fun handlePermissionsCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            when (call.method) {
                "getStatus" -> {
                    // 读状态之前先把系统的“暂停”状态和规则对齐一次：刚执行完 `dpm set-device-owner`
                    // 回到应用点“重新检测”时，正在生效的锁定要立刻暂停，而不是等下一次规则变化。
                    // 不是设备所有者时 sync 立刻返回，没有额外开销。
                    DeepMode.sync(activity)
                    val accessibilityConfigured = Permissions.isAccessibilityConfigured(activity)
                    val accessibilityConnected = Permissions.isAccessibilityConnected()
                    result.success(
                        mapOf(
                            // accessibility 保留为“真正可用”（服务已连接），兼容旧字段；
                            // 界面用拆开的两个字段区分“开关开着”和“服务真的在跑”。
                            "accessibility" to accessibilityConnected,
                            "accessibilityConfigured" to accessibilityConfigured,
                            "accessibilityConnected" to accessibilityConnected,
                            "guardRunning" to GuardService.isRunning,
                            "guardStartError" to GuardService.startError,
                            "batteryExempt" to Permissions.isIgnoringBatteryOptimizations(activity),
                            "notificationsEnabled" to Permissions.areNotificationsEnabled(activity),
                            "deviceAdmin" to DeepMode.isAdminActive(activity),
                            "deviceOwner" to DeepMode.isDeviceOwner(activity),
                            "activityStatsEnabled" to ActivityStats.isEnabled(activity),
                        ),
                    )
                }

                "setActivityStats" -> {
                    val enabled = call.arguments as? Boolean
                    if (enabled == null) {
                        result.error(ERROR_BAD_ARGS, "缺少统计开关参数", null)
                        return
                    }
                    ActivityStats.setEnabled(activity, enabled)
                    result.success(ActivityStats.isEnabled(activity))
                    return
                }

                "openAccessibilitySettings" -> {
                    Permissions.openAccessibilitySettings(activity)
                    result.success(null)
                }

                "startGuard" -> {
                    GuardService.ensureRunning(activity)
                    result.success(GuardService.isRunning)
                }

                "requestBatteryExemption" -> {
                    Permissions.requestIgnoreBatteryOptimizations(activity)
                    result.success(null)
                }

                "openNotificationSettings" -> {
                    Permissions.openNotificationSettings(activity)
                    result.success(null)
                }

                "requestDeviceAdmin" -> {
                    DeepMode.requestAdmin(activity)
                    result.success(null)
                }

                "leaveDeepMode" -> {
                    // 还有没到期的锁定时不让退出：退出会放掉所有被系统暂停的应用，锁定就只剩无障碍服务这一层，
                    // 而那一层去系统设置里关掉服务就没了。界面里这种时候本来就没有这个按钮，这里是第二道闸。
                    // 电脑上的 adb 退出命令（LeaveDeepModeReceiver）不经过这里——那是 AppLocker 打不开时的救急通道。
                    if (lockStore.all(System.currentTimeMillis()).isNotEmpty()) {
                        result.error(ERROR_LOCKS_ACTIVE, LOCKS_ACTIVE_MESSAGE, null)
                        return
                    }
                    // 系统移除设备管理器是异步的，DeepMode.leave 返回时还没移除完。放到后台线程去做并等它
                    // 真的移除，再回主线程回复：界面随后刷新读到的才是最终状态（否则会短暂显示“已激活”）。
                    Thread {
                        val ok = runCatching { DeepMode.leave(activity) }.getOrDefault(false)
                        DeepMode.awaitAdminRemoved(activity)
                        activity.runOnUiThread { result.success(ok) }
                    }.start()
                }

                else -> result.notImplemented()
            }
        }.onFailure { error ->
            result.error(ERROR_INTERNAL, error.message ?: error.toString(), null)
        }
    }

    // ---- app_locker/terms：条款确认 ----

    private fun handleTermsCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            when (call.method) {
                "getStatus" -> result.success(termsStatus())

                "accept" -> {
                    Terms.accept(activity)
                    // 用户刚点了确认、界面在前台，这是启动守护服务最稳的时机。
                    GuardService.ensureRunning(activity)
                    // 守护服务的常驻通知要靠通知权限才显示得出来，趁现在申请一次。
                    requestNotificationsIfNeeded()
                    result.success(termsStatus())
                }

                else -> result.notImplemented()
            }
        }.onFailure { error ->
            result.error(ERROR_INTERNAL, error.message ?: error.toString(), null)
        }
    }

    /**
     * Android 13 起通知是运行时权限：没授权时前台服务照常运行，但它的通知会被系统藏起来，
     * 用户就看不到“守护中”这条提醒。弹窗只在用户没授权时出现；用户拒绝过两次后系统不再弹，
     * 那时只能去系统设置里开（[Permissions.openNotificationSettings]）。
     */
    private fun requestNotificationsIfNeeded() {
        if (activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    private fun termsStatus(): Map<String, Any> = mapOf(
        "accepted" to Terms.isAccepted(activity),
        "version" to Terms.VERSION,
    )

    // ---- app_locker/updates：应用内更新（下载在 Flutter 侧，这里只负责系统相关的部分） ----

    private fun handleUpdatesCall(call: MethodCall, result: MethodChannel.Result) {
        runCatching {
            when (call.method) {
                "version" -> result.success(AppUpdates.currentVersion(activity))

                "osVersion" -> result.success(AppUpdates.osVersion())

                "canInstall" -> result.success(AppUpdates.canInstallPackages(activity))

                "openInstallPermissionSettings" -> {
                    AppUpdates.openInstallPermissionSettings(activity)
                    result.success(null)
                }

                "updateDirectory" -> result.success(AppUpdates.updateDirectory(activity).absolutePath)

                "install" -> result.success(
                    AppUpdates.install(activity, call.argument<String>("path") ?: ""),
                )

                else -> result.notImplemented()
            }
        }.onFailure { error ->
            result.error(ERROR_INTERNAL, error.message ?: error.toString(), null)
        }
    }

    // ---- 应用安装/卸载事件：通知界面刷新列表 ----

    private fun registerPackageReceiver() {
        if (packageReceiver != null) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                eventSink?.success(mapOf("type" to EVENT_PACKAGES_CHANGED))
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_PACKAGE_ADDED)
            addAction(Intent.ACTION_PACKAGE_REMOVED)
            addAction(Intent.ACTION_PACKAGE_REPLACED)
            addDataScheme("package")
        }
        // 只接收系统广播（PACKAGE_*），targetSdk 34+ 无需指定导出标志。
        activity.registerReceiver(receiver, filter)
        packageReceiver = receiver
    }

    private fun unregisterPackageReceiver() {
        packageReceiver?.let { receiver ->
            runCatching { activity.unregisterReceiver(receiver) }
        }
        packageReceiver = null
    }

    companion object {
        const val CHANNEL_LOCKS = "app_locker/locks"
        const val CHANNEL_APPS = "app_locker/apps"
        const val CHANNEL_PERMISSIONS = "app_locker/permissions"
        const val CHANNEL_TERMS = "app_locker/terms"
        const val CHANNEL_UPDATES = "app_locker/updates"
        const val CHANNEL_EVENTS = "app_locker/events"

        const val EVENT_PACKAGES_CHANGED = "packagesChanged"

        private const val ERROR_BAD_ARGS = "bad_args"
        private const val ERROR_INVALID_RULE = "invalid_rule"
        private const val ERROR_ALREADY_LOCKED = "already_locked"
        private const val ERROR_LOCKS_ACTIVE = "locks_active"
        private const val ERROR_INTERNAL = "internal"

        private const val ALREADY_LOCKED_MESSAGE = "这个应用已经锁定，到期前不能再改"
        private const val LOCKS_ACTIVE_MESSAGE = "还有没到期的锁定，不能退出深度模式"

        private const val REQUEST_NOTIFICATIONS = 7001
    }
}
