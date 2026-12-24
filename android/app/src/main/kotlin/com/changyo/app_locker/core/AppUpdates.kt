package com.changyo.app_locker.core

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import java.io.File

/**
 * 应用内更新要用到的几件事：读自己的版本号、判断能不能安装、把安装包交给系统安装器。
 *
 * 下载在 Flutter 侧（lib/src/state/update_controller.dart）。这里不会、也没法自己把包装上：
 * 只是把下载好的安装包交给系统安装器，装不装由系统安装器的界面让用户确认。
 */
object AppUpdates {
    private const val TAG = "AppLocker"

    /** 系统里实际安装的版本号（versionName，来自 pubspec.yaml 的 version）。 */
    fun currentVersion(context: Context): String = runCatching {
        context.packageManager
            .getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0L))
            .versionName ?: ""
    }.getOrDefault("")

    /** 系统版本（例如 "Android 15"），提交反馈时附带。 */
    fun osVersion(): String = "Android ${Build.VERSION.RELEASE}"

    /** 用户是否已经在系统设置里允许本应用“安装未知应用”。 */
    fun canInstallPackages(context: Context): Boolean =
        context.packageManager.canRequestPackageInstalls()

    /** 打开“允许来自此来源的应用”设置页（只针对本应用）。 */
    fun openInstallPermissionSettings(context: Context) {
        context.startActivity(
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ),
        )
    }

    /** 下载安装包的目录：应用私有的缓存目录，卸载时随应用一起清掉。 */
    fun updateDirectory(context: Context): File =
        File(context.cacheDir, "updates").apply { mkdirs() }

    /**
     * 把下载好的安装包交给系统安装器。返回 false 表示系统没有能处理它的界面。
     *
     * 安装包通过 FileProvider 交给系统：AndroidManifest.xml 里的 FileProvider 只开放
     * cache/updates/ 这一个目录（res/xml/file_paths.xml），系统读不到本应用别的文件。
     */
    fun install(context: Context, path: String): Boolean {
        val file = File(path)
        if (!file.isFile) return false
        return try {
            val uri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                file,
            )
            context.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
            true
        } catch (error: Exception) {
            Log.w(TAG, "update: cannot open installer (${error.javaClass.simpleName}: ${error.message})")
            false
        }
    }
}
