package com.changyo.app_locker.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** 拦截页/拦截层的文字组装（原生侧自用，和 Flutter 侧的 format.dart 是各自独立的展示文案）。 */
object BlockerTexts {

    private val clockFormatter = DateTimeFormatter.ofPattern("HH:mm")
    private val dateFormatter = DateTimeFormatter.ofPattern("MM月dd日")

    /** “剩余 45 分 12 秒”这类剩余时长文案。 */
    fun remainingText(rule: LockRule, nowMillis: Long): String {
        val end = rule.currentWindowEndMillis(nowMillis)
        if (end <= nowMillis) return "即将解锁"
        val totalSeconds = (end - nowMillis) / 1000
        val hours = totalSeconds / 3600
        val minutes = (totalSeconds % 3600) / 60
        val seconds = totalSeconds % 60
        return when {
            hours > 0 -> "剩余 %d 小时 %02d 分".format(hours, minutes)
            minutes > 0 -> "剩余 %d 分 %02d 秒".format(minutes, seconds)
            else -> "剩余 %d 秒".format(seconds)
        }
    }

    /** 规则说明文案，如“每天 22:00 – 次日 07:00”。 */
    fun windowInfoText(rule: LockRule): String = when (rule.mode) {
        LockMode.COUNTDOWN ->
            "倒计时锁定 · 解锁时间 ${formatDateTime(rule.untilMillis)}"

        LockMode.ONCE ->
            "锁定时段 ${formatDateTime(rule.startAtMillis)} 至 ${formatDateTime(rule.untilMillis)}"

        LockMode.DAILY -> {
            val days = rule.daysOfWeek?.takeIf { it.size < 7 }
            val dayText = if (days == null) "每天" else days.sorted().joinToString("、", transform = ::weekdayName)
            val crossesMidnight = rule.dailyEndMinutes <= rule.dailyStartMinutes
            val endPrefix = if (crossesMidnight) "次日 " else ""
            "$dayText ${minutesToClock(rule.dailyStartMinutes)} – $endPrefix${minutesToClock(rule.dailyEndMinutes)}"
        }
    }

    fun minutesToClock(minutesSinceMidnight: Int): String =
        "%02d:%02d".format(minutesSinceMidnight / 60, minutesSinceMidnight % 60)

    fun weekdayName(day: Int): String = when (day) {
        1 -> "周一"; 2 -> "周二"; 3 -> "周三"; 4 -> "周四"
        5 -> "周五"; 6 -> "周六"; 7 -> "周日"
        else -> "未知"
    }

    private fun formatDateTime(millis: Long): String {
        val zone = ZoneId.systemDefault()
        val dateTime = Instant.ofEpochMilli(millis).atZone(zone)
        val today = LocalDate.now(zone)
        val dayLabel = when (dateTime.toLocalDate()) {
            today -> "今天"
            today.plusDays(1) -> "明天"
            else -> dateTime.format(dateFormatter)
        }
        return "$dayLabel ${dateTime.toLocalTime().format(clockFormatter)}"
    }
}
