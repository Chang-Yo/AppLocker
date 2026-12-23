package com.changyo.app_locker.apps

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import java.io.ByteArrayOutputStream

/**
 * 通过 PackageManager 读取设备上可启动的应用（含系统应用）。
 *
 * 只列出“有启动入口”的应用：没有桌面入口的包（服务、库）本来也无法被打开，
 * 锁它们没有意义，列出来只会干扰选择。
 */
class InstalledAppsRepository(private val context: Context) {

    private val packageManager: PackageManager = context.packageManager

    fun listLaunchableApps(): List<Map<String, Any?>> {
        val launcherIntent = Intent(Intent.ACTION_MAIN, null)
            .addCategory(Intent.CATEGORY_LAUNCHER)
        val activities = packageManager.queryIntentActivities(
            launcherIntent,
            PackageManager.ResolveInfoFlags.of(0L),
        )
        return activities.asSequence()
            .mapNotNull { it.activityInfo?.applicationInfo }
            .filter { it.packageName != context.packageName }
            .distinctBy { it.packageName }
            .map { toDartMap(it) }
            .sortedWith(compareBy({ it["isSystem"] as Boolean }, { (it["label"] as String).lowercase() }))
            .toList()
    }

    private fun toDartMap(info: ApplicationInfo): Map<String, Any?> = mapOf(
        "packageName" to info.packageName,
        "label" to packageManager.getApplicationLabel(info).toString(),
        "isSystem" to ((info.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
    )

    /** 应用图标的 PNG 字节，供 Flutter 侧显示；取不到时返回 null。 */
    fun iconPng(packageName: String, sizePx: Int = ICON_SIZE_PX): ByteArray? = runCatching {
        val info = packageManager.getApplicationInfo(
            packageName,
            PackageManager.ApplicationInfoFlags.of(0L),
        )
        val bitmap = info.loadIcon(packageManager).toBitmap(sizePx)
        ByteArrayOutputStream().use { output ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
            output.toByteArray()
        }
    }.getOrNull()

    private fun Drawable.toBitmap(size: Int): Bitmap {
        if (this is BitmapDrawable && bitmap != null && bitmap.width == size && bitmap.height == size) {
            return bitmap
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        setBounds(0, 0, size, size)
        draw(Canvas(bitmap))
        return bitmap
    }

    private companion object {
        /** 144px 足够 48dp 图标在 3x 屏幕上清晰显示。 */
        const val ICON_SIZE_PX = 144
    }
}
