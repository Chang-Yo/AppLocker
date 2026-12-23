package com.changyo.app_locker.channels

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.changyo.app_locker.apps.InstalledAppsRepository
import com.changyo.app_locker.core.LockRule
import com.changyo.app_locker.core.LockStore
import com.changyo.app_locker.core.Permissions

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
                    val saved = lockStore.upsert(
                        rule.copy(createdAtMillis = rule.createdAtMillis.takeIf { it > 0 } ?: now),
                    )
                    result.success(saved.toDartMap(now))
                }

                "removeLock" -> {
                    val packageName = call.argument<String>("packageName")
                    if (packageName.isNullOrBlank()) {
                        result.error(ERROR_BAD_ARGS, "缺少 packageName", null)
                        return
                    }
                    result.success(lockStore.remove(packageName))
                }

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
                "getStatus" -> result.success(
                    mapOf(
                        "accessibility" to Permissions.isAccessibilityEnabled(activity),
                        "overlay" to Settings.canDrawOverlays(activity),
                    ),
                )

                "openAccessibilitySettings" -> {
                    Permissions.openAccessibilitySettings(activity)
                    result.success(null)
                }

                "openOverlaySettings" -> {
                    Permissions.openOverlaySettings(activity)
                    result.success(null)
                }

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
        const val CHANNEL_EVENTS = "app_locker/events"

        const val EVENT_PACKAGES_CHANGED = "packagesChanged"

        private const val ERROR_BAD_ARGS = "bad_args"
        private const val ERROR_INVALID_RULE = "invalid_rule"
        private const val ERROR_INTERNAL = "internal"
    }
}
