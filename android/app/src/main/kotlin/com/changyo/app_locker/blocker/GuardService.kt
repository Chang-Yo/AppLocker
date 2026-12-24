package com.changyo.app_locker.blocker

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityManager
import com.changyo.app_locker.MainActivity
import com.changyo.app_locker.R
import com.changyo.app_locker.core.ActivityStats
import com.changyo.app_locker.core.DeepMode
import com.changyo.app_locker.core.LockStore
import com.changyo.app_locker.core.Permissions
import com.changyo.app_locker.core.Terms

/**
 * 守护服务：一个常驻的前台服务，作用只有一个——让 AppLocker 的进程不被系统当成
 * “没用的后台应用”回收。
 *
 * 拦截本身由无障碍服务完成，但无障碍服务只是“被系统绑定”，用户在最近任务里划掉
 * AppLocker、或者系统内存紧张时，进程随时可能被杀，杀掉到系统重新绑定之间拦截是空的。
 * 前台服务是 Android 给第三方应用的最强“保活”手段：系统承诺不主动回收它，
 * 代价是通知栏必须常驻一条通知（[R.string.guard_notification_title]），用户随时能看到它在。
 *
 * 只有用户确认过条款（[Terms.isAccepted]）它才会启动。
 *
 * 深度模式（设备所有者）开启后，它还负责让系统对被锁应用的“暂停”状态始终和规则一致：
 * 规则变化时立刻对齐，锁定时段的开始/结束时刻各对齐一次（进程内定时器 + 系统闹钟双保险），
 * 有应用被安装、卸载、更新时也对齐一次（卸载重装会清掉系统里的“已暂停”状态），
 * 手机亮屏、解锁时也对齐一次（进程内定时器在休眠期间不走，见 [resyncTrigger]）。
 */
class GuardService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private var tickCount = 0
    private var alertPostedForDisconnect = false
    private var alertPending = false
    private val accessibilityManager by lazy { getSystemService(AccessibilityManager::class.java) }
    private val accessibilityStateListener =
        AccessibilityManager.AccessibilityServicesStateChangeListener { _ ->
            // 系统里无障碍开关或绑定状态变化后，立刻重发通知；不必等 30 秒心跳。
            handler.post { refreshNotification() }
        }
    private val alertTask = Runnable {
        alertPending = false
        val connected = Permissions.isAccessibilityConnected()
        val configured = Permissions.isAccessibilityConfigured(this@GuardService)
        val deepMode = DeepMode.isDeviceOwner(this@GuardService)
        if (configured && !connected && !deepMode && !alertPostedForDisconnect) {
            val manager = getSystemService(NotificationManager::class.java)
            val posted = runCatching {
                manager.createNotificationChannel(
                    NotificationChannel(
                        ALERT_CHANNEL_ID,
                        getString(R.string.guard_alert_channel_name),
                        NotificationManager.IMPORTANCE_HIGH,
                    ),
                )
                manager.notify(ALERT_NOTIFICATION_ID, buildAlertNotification())
            }.isSuccess
            if (posted) alertPostedForDisconnect = true
        }
    }
    private val ticker = object : Runnable {
        override fun run() {
            updateNotifications()
            // 匿名统计：大约每 10 分钟检查一次存活（当天已上报过会立刻返回），
            // 只要当前有生效中的锁定就记为活跃使用。
            if (tickCount++ % 20 == 0) ActivityStats.reportAlive(this@GuardService)
            val now = System.currentTimeMillis()
            if (LockStore.get(this@GuardService).all(now).any { it.isActiveAt(now) }) {
                ActivityStats.reportActive(this@GuardService)
            }
            handler.postDelayed(this, TICK_INTERVAL_MILLIS)
        }
    }
    private val rulesChanged: () -> Unit = { rescheduleSync(0L) }

    /**
     * 收到“系统的暂停状态可能和规则不一致了”的信号时，立刻对齐一次：
     *
     * - 应用被安装、卸载、更新：被锁应用被卸载重装后，系统里它是“没暂停”的，而 AppLocker 的记录里
     *   还写着“已暂停”。不补这一次对齐，重装后的应用就能直接打开（模拟器上实测到的绕过）。
     * - 亮屏、解锁：进程内的定时器在手机休眠时不走。锁定时段的起点或终点落在休眠期间的话，
     *   醒来时系统的状态还停在睡前，而兜底的系统闹钟不精确（没有“闹钟和提醒”权限时系统允许它
     *   晚很多，模拟器上 dumpsys alarm 显示的窗口是 1 小时）。用户醒来接着就要打开应用，
     *   所以在这里补一次。
     */
    private val resyncTrigger = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent?) {
            if (Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, "resync trigger: ${intent?.action}")
            rescheduleSync(0L)
        }
    }
    private val syncTask = Runnable {
        DeepMode.sync(this@GuardService)
        scheduleNextSync()
    }
    // 必须懒加载：属性初始化在构造函数里执行，那时系统还没把 context 交给 Service（attachBaseContext
    // 在构造之后才调用），直接写 Intent(this, ...) 会空指针崩溃。
    private val syncAlarm: PendingIntent by lazy {
        PendingIntent.getBroadcast(
            this,
            0,
            Intent(this, SyncReceiver::class.java).setAction(SyncReceiver.ACTION_SYNC),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    /** 只以“启动”方式运行，不提供绑定接口。 */
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        val foreground = goForeground()
        // 只接收系统广播，targetSdk 34+ 无需指定导出标志。
        // 亮屏、解锁的广播不带数据，和带 package 数据的 PACKAGE_* 不能放进同一个过滤器
        // （过滤器一旦声明了数据 scheme，不带数据的广播就匹配不上），所以分两次注册同一个接收器。
        registerReceiver(
            resyncTrigger,
            IntentFilter().apply {
                addAction(Intent.ACTION_PACKAGE_ADDED)
                addAction(Intent.ACTION_PACKAGE_REMOVED)
                addAction(Intent.ACTION_PACKAGE_REPLACED)
                addDataScheme("package")
            },
        )
        registerReceiver(
            resyncTrigger,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            },
        )
        runCatching {
            accessibilityManager.addAccessibilityServicesStateChangeListener(
                mainExecutor,
                accessibilityStateListener,
            )
        }
        // 深度模式：规则一变就对齐系统的“暂停”状态；到锁定时段的开始/结束时刻也各对齐一次。
        LockStore.get(this).addListener(rulesChanged)
        rescheduleSync(0L)
        if (foreground) updateNotifications()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 启动失败时 goForeground 已经 stopSelf；不要再用 START_STICKY 让系统反复拉起。
        if (!goForeground()) return START_NOT_STICKY
        restartTicker()
        rescheduleSync(0L)
        updateNotifications()
        ActivityStats.reportAlive(this)
        val now = System.currentTimeMillis()
        if (LockStore.get(this).all(now).any { it.isActiveAt(now) }) ActivityStats.reportActive(this)
        // 被系统杀掉后由系统自动重启（START_STICKY）。
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(ticker)
        handler.removeCallbacks(syncTask)
        handler.removeCallbacks(alertTask)
        runCatching { accessibilityManager.removeAccessibilityServicesStateChangeListener(accessibilityStateListener) }
        LockStore.get(this).removeListener(rulesChanged)
        runCatching { unregisterReceiver(resyncTrigger) }
        getSystemService(AlarmManager::class.java).cancel(syncAlarm)
        runCatching { getSystemService(NotificationManager::class.java).cancel(ALERT_NOTIFICATION_ID) }
        if (instance === this) instance = null
        // 启动失败（startForeground 被拒 → stopSelf）会走到这里，把“已请求启动”一并撤掉。
        startRequested = false
        super.onDestroy()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // android:stopWithTask="false"：用户划掉任务后服务继续运行，这里只记一条日志。
        Log.i(TAG, "guard: task removed, service keeps running")
        super.onTaskRemoved(rootIntent)
    }

    private fun goForeground(): Boolean {
        return try {
            // Android 14（API 34）起前台服务必须声明类型，且 specialUse 这个类型是 API 34 才有的。
            // Android 13 不认识它，也不要求类型，用两参数版本启动即可。
            val connected = Permissions.isAccessibilityConnected()
            val configured = Permissions.isAccessibilityConfigured(this)
            val deepMode = DeepMode.isDeviceOwner(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    buildNotification(connected, configured, deepMode),
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, buildNotification(connected, configured, deepMode))
            }
            lastStartError = null
            true
        } catch (error: Exception) {
            // 从后台启动前台服务被系统拒绝（ForegroundServiceStartNotAllowedException）等。
            // 不停掉的话，系统会在几秒后以“没有调用 startForeground”为由杀掉整个进程。
            lastStartError = START_ERROR_FOREGROUND_FAILED
            Log.w(TAG, "guard: startForeground failed, stopping (${error.javaClass.simpleName}: ${error.message})")
            stopSelf()
            false
        }
    }

    private fun restartTicker() {
        handler.removeCallbacks(ticker)
        handler.postDelayed(ticker, TICK_INTERVAL_MILLIS)
    }

    private fun rescheduleSync(delayMillis: Long) {
        handler.removeCallbacks(syncTask)
        handler.postDelayed(syncTask, delayMillis)
    }

    /**
     * 在最近的“锁定开始 / 结束”时刻安排一次对齐：进程活着时用自己的定时器，
     * 另外再挂一个系统闹钟，进程被杀过也能被叫醒（SyncReceiver）。
     */
    private fun scheduleNextSync() {
        val alarms = getSystemService(AlarmManager::class.java)
        val now = System.currentTimeMillis()
        val next = LockStore.get(this).nextBoundaryMillis(now)
        alarms.cancel(syncAlarm)
        if (next <= 0L) return
        val at = next + BOUNDARY_SLACK_MILLIS
        rescheduleSync(at - now)
        if (alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, syncAlarm)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, syncAlarm)
        }
    }

    /**
     * 更新常驻通知，并在“设置里还开着但服务确实断了”时补一条高优先级提醒。
     * 深度模式（设备所有者）生效时不发“失效”提醒，因为锁定仍由系统执行。
     */
    private fun updateNotifications() {
        val connected = Permissions.isAccessibilityConnected()
        val configured = Permissions.isAccessibilityConfigured(this)
        val deepMode = DeepMode.isDeviceOwner(this)
        val manager = getSystemService(NotificationManager::class.java)
        runCatching { manager.notify(NOTIFICATION_ID, buildNotification(connected, configured, deepMode)) }

        val shouldAlert = configured && !connected && !deepMode
        if (shouldAlert) {
            // 等服务绑定稳定一下再提醒，避免开机或刚开启无障碍时的短暂“已配置但还没连上”误报。
            if (!alertPostedForDisconnect && !alertPending) {
                alertPending = true
                handler.removeCallbacks(alertTask)
                handler.postDelayed(alertTask, ALERT_GRACE_MILLIS)
            }
        } else {
            handler.removeCallbacks(alertTask)
            alertPending = false
            alertPostedForDisconnect = false
            runCatching { manager.cancel(ALERT_NOTIFICATION_ID) }
        }
    }

    private fun buildNotification(connected: Boolean, configured: Boolean, deepMode: Boolean): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, getString(R.string.guard_channel_name), NotificationManager.IMPORTANCE_LOW),
        )
        val (title, text) = when {
            connected -> R.string.guard_notification_title to R.string.guard_notification_text_on
            deepMode -> R.string.guard_notification_title_deep_mode to R.string.guard_notification_text_deep_mode_off
            configured -> R.string.guard_notification_title_failed to R.string.guard_notification_text_disconnected
            else -> R.string.guard_notification_title_failed to R.string.guard_notification_text_off
        }
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_guard)
            .setContentTitle(getString(title))
            .setContentText(getString(text))
            .setContentIntent(
                if (connected) openAppPendingIntent() else accessibilitySettingsPendingIntent(),
            )
            .setOngoing(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun buildAlertNotification(): Notification =
        Notification.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_guard)
            .setContentTitle(getString(R.string.guard_alert_title))
            .setContentText(getString(R.string.guard_alert_text))
            .setContentIntent(accessibilitySettingsPendingIntent())
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_STATUS)
            .build()

    private fun openAppPendingIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP,
        ),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun accessibilitySettingsPendingIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        1,
        Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    companion object {
        private const val TAG = "AppLocker"
        private const val CHANNEL_ID = "guard"
        private const val ALERT_CHANNEL_ID = "guard_alert"
        private const val NOTIFICATION_ID = 1001
        private const val ALERT_NOTIFICATION_ID = 1002
        private const val TICK_INTERVAL_MILLIS = 30_000L
        private const val ALERT_GRACE_MILLIS = 5_000L
        private const val BOUNDARY_SLACK_MILLIS = 1000L
        private const val START_ERROR_BACKGROUND = "background_restricted"
        private const val START_ERROR_FOREGROUND_FAILED = "foreground_failed"

        @Volatile
        private var instance: GuardService? = null

        // 已经向系统请求启动、但 onCreate 还没执行的那一小段时间。服务的创建是异步的，
        // 不记这个的话界面刚点完“确认”或“重试”立刻读状态，会读到“未运行”。
        @Volatile
        private var startRequested = false

        // 上一次启动失败的原因（startForegroundService 被拒 / startForeground 抛异常）。
        // 成功进入前台后清空，界面用它区分“没启动”和“为什么没启动”。
        @Volatile
        private var lastStartError: String? = null

        /** 服务是否正在运行（含已请求启动、马上就绪的那一瞬）。 */
        val isRunning: Boolean get() = instance != null || startRequested

        /** 启动守护服务失败的原因；没有失败过（或后来启动成功）时为 null。 */
        val startError: String? get() = lastStartError

        /**
         * 启动守护服务。条款未确认时直接不启动；调用方处在后台时系统可能拒绝
         * （Android 12+ 不允许后台应用启动前台服务），被拒绝只是返回 false，不抛异常。
         */
        fun ensureRunning(context: Context): Boolean {
            if (!Terms.isAccepted(context)) return false
            if (isRunning) return true
            return try {
                startRequested = true
                lastStartError = null
                context.startForegroundService(Intent(context, GuardService::class.java))
                true
            } catch (error: Exception) {
                startRequested = false
                lastStartError = START_ERROR_BACKGROUND
                Log.w(TAG, "guard: start rejected (${error.javaClass.simpleName}: ${error.message})")
                false
            }
        }

        /**
         * 立刻重发一次通知并重排定时刷新。无障碍服务连上或断开时调用（通知文字要反映“拦截是否真的生效”）；
         * 界面回到前台时也调用（通知权限刚被允许时，之前被系统藏起来的通知不会自动补发）。
         */
        fun refreshNotification() {
            val service = instance ?: return
            service.updateNotifications()
            service.restartTicker()
        }
    }
}
