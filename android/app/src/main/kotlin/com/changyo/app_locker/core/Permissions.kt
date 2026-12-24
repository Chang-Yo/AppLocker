package com.changyo.app_locker.core

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import com.changyo.app_locker.blocker.AppLockAccessibilityService

/** 敏感权限的状态检查与跳转。所有权限都必须由用户亲自在系统界面里授予。 */
object Permissions {

    /**
     * 直达单个无障碍服务的详情页。
     * AOSP 里存在这个 action（Settings.ACTION_ACCESSIBILITY_DETAILS_SETTINGS），
     * 但没有写进公开 SDK，所以这里用字符串常量；页面不存在时回退到无障碍列表页。
     */
    private const val ACTION_ACCESSIBILITY_DETAILS_SETTINGS =
        "android.settings.ACCESSIBILITY_DETAILS_SETTINGS"

    private fun serviceComponent(context: Context): ComponentName =
        ComponentName(context, AppLockAccessibilityService::class.java)

    /**
     * 无障碍服务是否已在系统设置中开启。只看设置里的开关和启用列表，
     * **不代表服务真的连上了**：进程被杀或被厂商安全管控移除绑定后，
     * 这个列表里可能暂时还留着 AppLocker 的条目。
     */
    fun isAccessibilityConfigured(context: Context): Boolean {
        val masterEnabled = Settings.Secure.getInt(
            context.contentResolver,
            Settings.Secure.ACCESSIBILITY_ENABLED,
            0,
        ) == 1
        if (!masterEnabled) return false
        val enabledList = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val target = serviceComponent(context)
        return enabledList.split(':').any { entry ->
            ComponentName.unflattenFromString(entry) == target
        }
    }

    /** 无障碍服务此刻是否真的被系统绑定并运行（只有这时拦截才生效）。 */
    fun isAccessibilityConnected(): Boolean = AppLockAccessibilityService.isConnected()

    /** 跳到系统的无障碍页面；优先直达本服务那一页。 */
    fun openAccessibilitySettings(context: Context) {
        val detailIntent = Intent(ACTION_ACCESSIBILITY_DETAILS_SETTINGS)
            .putExtra(Intent.EXTRA_COMPONENT_NAME, serviceComponent(context).flattenToString())
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val opened = runCatching { context.startActivity(detailIntent) }.isSuccess
        if (!opened) {
            runCatching {
                context.startActivity(
                    Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }
        }
    }

    /** 电池优化是否已对本应用关闭（系统里显示为“不受限制 / 允许后台运行”）。 */
    fun isIgnoringBatteryOptimizations(context: Context): Boolean =
        context.getSystemService(PowerManager::class.java)
            .isIgnoringBatteryOptimizations(context.packageName)

    /**
     * 弹出系统对话框“允许 AppLocker 始终在后台运行吗？”。
     * 这是守护服务能不能在“一键清理”里活下来的关键：各厂商的省电策略都尊重这个白名单。
     * 设备没有这个页面时退回应用详情页，让用户自己去改。
     */
    fun requestIgnoreBatteryOptimizations(context: Context) {
        val intent = Intent(
            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
            Uri.parse("package:${context.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (!runCatching { context.startActivity(intent) }.isSuccess) openAppDetails(context)
    }

    /** 用户是否关闭了本应用的通知（Android 13 起可以按应用整体关闭）。 */
    fun areNotificationsEnabled(context: Context): Boolean =
        context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    /** 跳到本应用的通知设置页。 */
    fun openNotificationSettings(context: Context) {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (!runCatching { context.startActivity(intent) }.isSuccess) openAppDetails(context)
    }

    private fun openAppDetails(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
