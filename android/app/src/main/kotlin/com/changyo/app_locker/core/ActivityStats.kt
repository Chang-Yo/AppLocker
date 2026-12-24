package com.changyo.app_locker.core

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import com.changyo.app_locker.BuildConfig
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * 匿名的每日使用统计（守护服务在后台就能上报，不依赖打开界面）。
 *
 * 每天最多两次请求，内容只有：
 * - day：北京时间的日期（YYYY-MM-DD）
 * - id：当天随机生成的 UUID v4（服务端只保存它的哈希，零点换新，不跨天追踪）
 * - active：今天是否使用过锁定功能
 *
 * 任何一次成功上报都算“安装存活”；active=true 表示“活跃使用”。只要 App 还装在手机上、
 * 守护服务还在跑，每天就会报一次存活；用户卸载后自然停止上报。
 *
 * 默认开启；用户可在“关于”页底部的“匿名使用统计”里关闭。关闭后不再发起任何统计请求。
 * 未确认当前条款时也不会上报。失败不影响任何功能，10 分钟后再重试。
 */
object ActivityStats {
    private const val TAG = "AppLocker"
    private const val PREFS_NAME = "app_locker_activity"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_DAY = "day"
    private const val KEY_ID = "id"
    private const val KEY_ALIVE_DAY = "alive_day"
    private const val KEY_ACTIVE_DAY = "active_day"
    private const val KEY_RETRY_DAY = "retry_day"
    private const val KEY_RETRY_AT = "retry_at"
    private const val RETRY_DELAY_MILLIS = 10 * 60 * 1000L
    private const val TIMEOUT_MILLIS = 5000
    private val BEIJING = ZoneOffset.ofHours(8)
    private val executor = Executors.newSingleThreadScheduledExecutor()

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean = prefs(context).getBoolean(KEY_ENABLED, true)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
        if (enabled) reportAlive(context)
    }

    /** 上报“今天仍然安装着 AppLocker”（安装存活）。 */
    fun reportAlive(context: Context) = request(context, active = false)

    /** 上报“今天使用过锁定功能”（活跃使用）；同时也会算作当天存活。 */
    fun reportActive(context: Context) = request(context, active = true)

    private fun request(context: Context, active: Boolean) {
        val app = context.applicationContext
        if (!isEnabled(app) || !Terms.isAccepted(app)) return
        val now = System.currentTimeMillis()
        val day = dayAt(now)
        val prefs = prefs(app)
        if (active) {
            if (prefs.getString(KEY_ACTIVE_DAY, null) == day) return
        } else if (prefs.getString(KEY_ALIVE_DAY, null) == day) {
            return
        }
        if (prefs.getString(KEY_RETRY_DAY, null) == day && now < prefs.getLong(KEY_RETRY_AT, 0L)) return
        executor.execute { send(app, active) }
    }

    private fun send(context: Context, active: Boolean) {
        val now = System.currentTimeMillis()
        val day = dayAt(now)
        val prefs = prefs(context)
        if (!prefs.getBoolean(KEY_ENABLED, true) || !Terms.isAccepted(context)) return
        if (active) {
            if (prefs.getString(KEY_ACTIVE_DAY, null) == day) return
        } else if (prefs.getString(KEY_ALIVE_DAY, null) == day) {
            return
        }
        if (prefs.getString(KEY_RETRY_DAY, null) == day && now < prefs.getLong(KEY_RETRY_AT, 0L)) return
        val id = dailyId(prefs, day)
        val payload = JSONObject()
            .put("day", day)
            .put("id", id)
            .put("active", active)
            .toString()
            .toByteArray(Charsets.UTF_8)
        val ok = post(payload)
        val editor = prefs.edit()
        if (ok) {
            editor.putString(KEY_ALIVE_DAY, day)
            if (active) editor.putString(KEY_ACTIVE_DAY, day)
            editor.remove(KEY_RETRY_DAY).remove(KEY_RETRY_AT)
            editor.apply()
        } else {
            val retryAt = System.currentTimeMillis() + RETRY_DELAY_MILLIS
            editor.putString(KEY_RETRY_DAY, day).putLong(KEY_RETRY_AT, retryAt).apply()
            executor.schedule({ send(context, active) }, RETRY_DELAY_MILLIS, TimeUnit.MILLISECONDS)
        }
    }

    /** 同一天复用同一个随机编号；过了北京时间零点换新。 */
    private fun dailyId(prefs: SharedPreferences, day: String): String {
        val savedDay = prefs.getString(KEY_DAY, null)
        val savedId = prefs.getString(KEY_ID, null)
        if (savedDay == day && !savedId.isNullOrEmpty()) return savedId
        val id = UUID.randomUUID().toString()
        prefs.edit().putString(KEY_DAY, day).putString(KEY_ID, id).apply()
        return id
    }

    private fun post(payload: ByteArray): Boolean {
        val base = BuildConfig.SITE_BASE_URL.trimEnd('/')
        val connection = (URL("$base/api/activity").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = TIMEOUT_MILLIS
            readTimeout = TIMEOUT_MILLIS
            doOutput = true
            setRequestProperty("Content-Type", "application/json; charset=utf-8")
            setRequestProperty("User-Agent", "AppLocker")
            setFixedLengthStreamingMode(payload.size)
        }
        return try {
            connection.outputStream.use { it.write(payload) }
            val code = connection.responseCode
            if (code != 204 && Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, "activity: server returned $code")
            code == 204
        } catch (error: Exception) {
            if (Log.isLoggable(TAG, Log.DEBUG)) {
                Log.d(TAG, "activity: report failed (${error.javaClass.simpleName}: ${error.message})")
            }
            false
        } finally {
            connection.disconnect()
        }
    }

    private fun dayAt(nowMillis: Long): String =
        Instant.ofEpochMilli(nowMillis).atOffset(BEIJING).toLocalDate().toString()
}
