package com.changyo.app_locker.core

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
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

    /** 无障碍服务是否已在系统设置中开启（服务正在运行也算）。 */
    fun isAccessibilityEnabled(context: Context): Boolean {
        if (AppLockAccessibilityService.isConnected()) return true
        val enabledList = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ) ?: return false
        val target = serviceComponent(context)
        return enabledList.split(':').any { entry ->
            ComponentName.unflattenFromString(entry) == target
        }
    }

    /** 悬浮窗权限（“显示在其他应用上层”）。 */
    fun canDrawOverlays(context: Context): Boolean = Settings.canDrawOverlays(context)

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

    /** 跳到悬浮窗授权页。 */
    fun openOverlaySettings(context: Context) {
        val packageIntent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${context.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val opened = runCatching { context.startActivity(packageIntent) }.isSuccess
        if (!opened) {
            runCatching {
                context.startActivity(
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }
        }
    }
}
