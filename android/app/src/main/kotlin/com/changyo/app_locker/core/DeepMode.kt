package com.changyo.app_locker.core

import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.SystemClock
import android.util.Log
import com.changyo.app_locker.R
import com.changyo.app_locker.blocker.LockAdminReceiver

/**
 * “加固”的两档能力，都需要用户自己开启：
 *
 * 1. 设备管理应用（[isAdminActive]）：在应用里点一下，系统弹窗确认即可。
 *    拿到的是身份而不是权限：系统设置里的“强行停止”点了没有反应，卸载要先停用它。
 *    它挡不住电脑上的 adb 命令（Android 17 模拟器实测 am force-stop 仍会把它杀掉）。
 *
 * 2. 设备所有者（[isDeviceOwner]，界面里叫“深度模式”）：只能用电脑 adb 执行一条命令来设置
 *    （见 docs/usage.md“深度模式（设备所有者）”）。拿到之后锁定不再靠“盖一层界面”，而是由系统直接把被锁应用
 *    **暂停**（[DevicePolicyManager.setPackagesSuspended]）：点图标时系统提示“被工作政策阻止”、
 *    进程根本不会启动、通知不显示、多任务里也没有。它比无障碍服务硬在两点——应用根本没有机会露出界面，
 *    而且执行者是系统：系统连 adb 的 am force-stop 都拒绝，卸载也被系统拦下（同样是实测结果）。
 *
 * 深度模式下所有正在生效的锁定都记在 [KEY_SUSPENDED] 里，[sync] 每次把“应有的暂停状态”
 * 和“记着的状态”对齐，所以进程被杀、手机重启都不会留下“该暂停的没暂停 / 该恢复的没恢复”。
 */
object DeepMode {
    private const val TAG = "AppLocker"
    private const val PREFS_NAME = "app_locker_store"
    private const val KEY_SUSPENDED = "deep_suspended_v1"
    private const val ADMIN_REMOVED_TIMEOUT_MILLIS = 2000L
    private const val ADMIN_REMOVED_POLL_MILLIS = 50L

    private fun dpm(context: Context): DevicePolicyManager =
        context.getSystemService(DevicePolicyManager::class.java)

    private fun admin(context: Context): ComponentName =
        ComponentName(context, LockAdminReceiver::class.java)

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isAdminActive(context: Context): Boolean = dpm(context).isAdminActive(admin(context))

    fun isDeviceOwner(context: Context): Boolean = dpm(context).isDeviceOwnerApp(context.packageName)

    /** 弹出系统的“激活设备管理应用”对话框。 */
    fun requestAdmin(activity: Activity) {
        val intent = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN)
            .putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, admin(activity))
            .putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION, activity.getString(R.string.admin_explanation))
        runCatching { activity.startActivity(intent) }
            .onFailure { Log.w(TAG, "device admin dialog unavailable", it) }
    }

    /**
     * 退出深度模式并停用设备管理应用，AppLocker 回到只靠无障碍服务的方式。
     * 返回是否成功。
     *
     * 界面里的“退出深度模式”只在没有任何没到期的锁定时才点得到：退出会放掉所有被系统暂停的应用，
     * 锁定就只剩无障碍服务这一层（判断在 LockerChannels）。电脑上的 adb 退出命令
     * （[com.changyo.app_locker.blocker.LeaveDeepModeReceiver]）不受这个限制——那是 AppLocker 打不开时的救急通道。
     * 这里不动锁定规则：还在的规则之后由无障碍服务拦截。
     *
     * 系统移除设备管理器是异步的：这个函数返回时可能还没移除完，调用方要立刻读状态的话，
     * 先在后台线程里调一次 [awaitAdminRemoved]。
     */
    fun leave(context: Context): Boolean {
        val manager = dpm(context)
        val prefs = prefs(context)
        // 先把还暂停着的应用全部恢复，再放弃设备所有者身份，否则它们会一直暂停。
        val suspended = prefs.getStringSet(KEY_SUSPENDED, emptySet()).orEmpty()
        if (suspended.isNotEmpty()) {
            runCatching { manager.setPackagesSuspended(admin(context), suspended.toTypedArray(), false) }
                .onFailure { Log.w(TAG, "release before leaving deep mode failed", it) }
        }
        prefs.edit().remove(KEY_SUSPENDED).apply()
        var ok = true
        if (manager.isDeviceOwnerApp(context.packageName)) {
            ok = runCatching { manager.clearDeviceOwnerApp(context.packageName) }
                .onFailure { Log.w(TAG, "clear device owner failed", it) }
                .isSuccess
        }
        if (manager.isAdminActive(admin(context))) {
            runCatching { manager.removeActiveAdmin(admin(context)) }
                .onFailure { Log.w(TAG, "remove active admin failed", it) }
        }
        return ok
    }

    /**
     * 等系统把设备管理器真正移除（[leave] 之后实测约半秒），最多等 [timeoutMillis]。
     * 里面有等待，只能在后台线程调用。
     */
    fun awaitAdminRemoved(context: Context, timeoutMillis: Long = ADMIN_REMOVED_TIMEOUT_MILLIS) {
        val deadline = SystemClock.uptimeMillis() + timeoutMillis
        while (isAdminActive(context) && SystemClock.uptimeMillis() < deadline) Thread.sleep(ADMIN_REMOVED_POLL_MILLIS)
    }

    /**
     * 把系统里的“暂停”状态和锁定规则对齐。不是设备所有者时什么也不做。
     * 规则变化、锁定时段开始/结束、开机、进程重启后、界面读取加固状态时都会调用。
     */
    fun sync(context: Context) {
        if (!isDeviceOwner(context)) return
        val manager = dpm(context)
        val prefs = prefs(context)
        val now = System.currentTimeMillis()
        val wanted = LockStore.get(context).all(now)
            .filter { it.isActiveAt(now) }
            .map { it.packageName }
            .toSet()
        val before = prefs.getStringSet(KEY_SUSPENDED, emptySet()).orEmpty()
        // 该暂停的：不在记录里的，以及记录里写着“已暂停”但系统里其实没暂停的
        // （比如被电脑上的命令解除过）。以系统的真实状态为准，不只看自己的记录。
        val toSuspend = wanted.filter { it !in before || !isSuspendedBySystem(context, it) }.toSet()
        val after = before.intersect(wanted).toMutableSet()

        if (toSuspend.isNotEmpty()) {
            val failed = runCatching {
                manager.setPackagesSuspended(admin(context), toSuspend.toTypedArray(), true).toSet()
            }.getOrElse { error ->
                // 调用本身失败时一个都没暂停成：全部算失败、不记进“已暂停”，留到下一次对齐再试。
                Log.w(TAG, "deep sync: suspend call failed", error)
                toSuspend.toSet()
            }
            val suspendedNow = toSuspend - failed
            after += suspendedNow
            if (suspendedNow.isNotEmpty()) ActivityStats.reportActive(context)
            Log.i(TAG, "deep sync: suspend $toSuspend, failed $failed")
        }

        val toRelease = before - wanted
        if (toRelease.isNotEmpty()) {
            val failed = runCatching { manager.setPackagesSuspended(admin(context), toRelease.toTypedArray(), false).toSet() }
                .getOrElse { error ->
                    // 恢复失败的应用继续记着，下一次对齐再试，否则它们会一直暂停。
                    Log.w(TAG, "deep sync: release call failed", error)
                    toRelease.toSet()
                }
            // 已经卸载的应用不用再记着。
            after += failed.filter { runCatching { context.packageManager.getPackageInfo(it, 0) }.isSuccess }
            Log.i(TAG, "deep sync: release $toRelease, failed $failed")
        }

        if (after != before) prefs.edit().putStringSet(KEY_SUSPENDED, after).apply()
    }

    /** 系统此刻是否真的把这个包暂停着。包不存在、查询失败都按“没暂停”算。 */
    private fun isSuspendedBySystem(context: Context, packageName: String): Boolean = runCatching {
        (context.packageManager.getApplicationInfo(packageName, 0).flags and ApplicationInfo.FLAG_SUSPENDED) != 0
    }.getOrDefault(false)
}
