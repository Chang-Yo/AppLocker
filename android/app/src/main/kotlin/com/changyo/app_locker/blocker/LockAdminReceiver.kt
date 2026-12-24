package com.changyo.app_locker.blocker

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent
import com.changyo.app_locker.R

/**
 * 设备管理应用的入口，同时是成为“设备所有者”（深度模式）的入口。
 *
 * 不申请任何管理策略：需要的只是“设备管理应用”这个身份本身——
 * 在系统设置里点“强行停止”没有反应，卸载前系统会要求先停用它（Android 17 模拟器实测）。
 */
class LockAdminReceiver : DeviceAdminReceiver() {

    /** 用户在系统设置里想停用本应用时，系统对话框里显示的话。 */
    override fun onDisableRequested(context: Context, intent: Intent): CharSequence =
        context.getString(R.string.admin_disable_warning)
}
