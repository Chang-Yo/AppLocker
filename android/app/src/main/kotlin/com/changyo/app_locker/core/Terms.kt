package com.changyo.app_locker.core

import android.content.Context

/**
 * 条款确认状态：用户必须在界面里确认“知晓风险并愿意继续使用”，守护服务才会启动。
 *
 * 条款内容有实质变化时把 [VERSION] 加一，已确认过旧版本的用户需要重新确认一次。
 * 确认结果和锁定规则放在同一个 SharedPreferences 文件里，只保存在本机。
 */
object Terms {
    /**
     * 当前条款的版本。
     * 2：锁定不能再解除或修改，只能等它到期或卸载 AppLocker。
     * 3：新增匿名使用统计（安装存活 / 活跃使用，可在“关于”页底部关闭）。
     * 4：打开应用及回到前台时自动检查更新（只读取版本信息，下载前仍需用户确认）。
     */
    const val VERSION = 4

    private const val PREFS_NAME = "app_locker_store"
    private const val KEY_ACCEPTED_VERSION = "terms_accepted_version"
    private const val KEY_ACCEPTED_AT = "terms_accepted_at"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /** 用户最后一次确认的是哪个版本；从未确认过返回 0。 */
    fun acceptedVersion(context: Context): Int =
        prefs(context).getInt(KEY_ACCEPTED_VERSION, 0)

    fun isAccepted(context: Context): Boolean = acceptedVersion(context) >= VERSION

    /** 同步写入（commit）：确认结果落盘之后才返回，紧接着的崩溃不会把它弄丢。 */
    fun accept(context: Context) {
        prefs(context).edit()
            .putInt(KEY_ACCEPTED_VERSION, VERSION)
            .putLong(KEY_ACCEPTED_AT, System.currentTimeMillis())
            .commit()
    }
}
