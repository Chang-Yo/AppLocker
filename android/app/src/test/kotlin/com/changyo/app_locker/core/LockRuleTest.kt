package com.changyo.app_locker.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * LockRule 的时间计算单元测试（纯 JVM，不依赖 Android）。
 * 固定时区 Asia/Shanghai，固定日期 2026-01-05（周一）。
 */
class LockRuleTest {

    private val zone: ZoneId = ZoneId.of("Asia/Shanghai")
    private val monday: LocalDate = LocalDate.of(2026, 1, 5)

    private fun millisAt(date: LocalDate, hour: Int, minute: Int): Long =
        date.atTime(LocalTime.of(hour, minute)).atZone(zone).toInstant().toEpochMilli()

    private fun countdown(from: Long, durationMinutes: Long) = LockRule(
        packageName = "com.example.app",
        mode = LockMode.COUNTDOWN,
        startAtMillis = 0L,
        untilMillis = from + durationMinutes * 60_000L,
        dailyStartMinutes = 0,
        dailyEndMinutes = 0,
        daysOfWeek = null,
        label = "示例应用",
        createdAtMillis = from,
    )

    private fun once(start: Long, end: Long) = LockRule(
        packageName = "com.example.app",
        mode = LockMode.ONCE,
        startAtMillis = start,
        untilMillis = end,
        dailyStartMinutes = 0,
        dailyEndMinutes = 0,
        daysOfWeek = null,
        label = "示例应用",
        createdAtMillis = start,
    )

    private fun daily(startMinutes: Int, endMinutes: Int, days: Set<Int>? = null) = LockRule(
        packageName = "com.example.app",
        mode = LockMode.DAILY,
        startAtMillis = 0L,
        untilMillis = 0L,
        dailyStartMinutes = startMinutes,
        dailyEndMinutes = endMinutes,
        daysOfWeek = days,
        label = "示例应用",
        createdAtMillis = 0L,
    )

    // ---- 倒计时 ----

    @Test
    fun countdown_isActiveBeforeUntil() {
        val from = millisAt(monday, 10, 0)
        val rule = countdown(from, 60)
        assertTrue(rule.isActiveAt(from + 30 * 60_000L, zone))
        assertFalse(rule.isActiveAt(from + 60 * 60_000L, zone))
        assertEquals(from + 60 * 60_000L, rule.currentWindowEndMillis(from + 1, zone))
        assertEquals(0L, rule.nextStartMillis(from, zone))
    }

    // ---- 单次时间段 ----

    @Test
    fun once_isActiveOnlyInsideWindow() {
        val start = millisAt(monday, 14, 0)
        val end = millisAt(monday, 16, 0)
        val rule = once(start, end)
        assertFalse(rule.isActiveAt(start - 1, zone))
        assertTrue(rule.isActiveAt(start, zone))
        assertTrue(rule.isActiveAt(end - 1, zone))
        assertFalse(rule.isActiveAt(end, zone))
        assertEquals(end, rule.currentWindowEndMillis(start + 60_000L, zone))
    }

    @Test
    fun once_futureRuleReportsNextStart() {
        val start = millisAt(monday, 20, 0)
        val end = millisAt(monday, 22, 0)
        val rule = once(start, end)
        val now = millisAt(monday, 9, 0)
        assertFalse(rule.isActiveAt(now, zone))
        assertEquals(start, rule.nextStartMillis(now, zone))
    }

    // ---- 每日重复 ----

    @Test
    fun daily_insideEveningWindow() {
        val rule = daily(startMinutes = 22 * 60, endMinutes = 23 * 60)
        assertTrue(rule.isActiveAt(millisAt(monday, 22, 30), zone))
        assertFalse(rule.isActiveAt(millisAt(monday, 21, 59), zone))
        assertFalse(rule.isActiveAt(millisAt(monday, 23, 0), zone))
    }

    @Test
    fun daily_windowCrossingMidnight() {
        val rule = daily(startMinutes = 22 * 60, endMinutes = 7 * 60)
        val tuesday = monday.plusDays(1)
        assertTrue("周一 23:00 应锁定", rule.isActiveAt(millisAt(monday, 23, 0), zone))
        assertTrue("周二 6:00（窗口是周一 22:00 开始）应锁定", rule.isActiveAt(millisAt(tuesday, 6, 0), zone))
        assertFalse("周二 7:00 窗口已结束", rule.isActiveAt(millisAt(tuesday, 7, 0), zone))
        assertFalse("周二 12:00 不在窗口内", rule.isActiveAt(millisAt(tuesday, 12, 0), zone))
        assertEquals(
            "当前窗口的结束时刻应是周二 7:00",
            millisAt(tuesday, 7, 0),
            rule.currentWindowEndMillis(millisAt(tuesday, 6, 0), zone),
        )
    }

    @Test
    fun daily_respectsSelectedWeekdaysForCrossMidnightWindow() {
        // 只有周一 22:00 – 周二 07:00 生效。
        val rule = daily(startMinutes = 22 * 60, endMinutes = 7 * 60, days = setOf(1))
        val tuesday = monday.plusDays(1)
        val sunday = monday.minusDays(1)
        assertTrue("周一 23:00 在窗口内", rule.isActiveAt(millisAt(monday, 23, 0), zone))
        assertTrue("周二 6:00 仍在周一开始的窗口内", rule.isActiveAt(millisAt(tuesday, 6, 0), zone))
        assertFalse("周日 23:00 不在（周日没被选中）", rule.isActiveAt(millisAt(sunday, 23, 0), zone))
    }

    @Test
    fun daily_nextStartFindsNextSelectedDay() {
        // 只在周三 09:00–10:00 生效；从周一 12:00 看下一次开始是周三 09:00。
        val rule = daily(startMinutes = 9 * 60, endMinutes = 10 * 60, days = setOf(3))
        val now = millisAt(monday, 12, 0)
        val wednesday = monday.plusDays(2)
        assertEquals(millisAt(wednesday, 9, 0), rule.nextStartMillis(now, zone))
    }

    @Test
    fun daily_equalStartAndEndIsInvalid() {
        val rule = daily(startMinutes = 9 * 60, endMinutes = 9 * 60)
        assertNull("开始等于结束时窗口无效", rule.activeWindowMillis(millisAt(monday, 9, 30), zone))
        assertEquals("校验应拒绝开始等于结束", "开始和结束时刻不能相同", LockRule.validate(rule, 0L))
    }

    // ---- 校验 ----

    @Test
    fun validateRejectsBadInputs() {
        val now = millisAt(monday, 10, 0)
        assertEquals(
            "倒计时结束时间必须在将来",
            "倒计时结束时间必须晚于当前时间",
            LockRule.validate(countdown(now, -1), now),
        )
        assertEquals(
            "单次时间段结束必须晚于开始",
            "结束时间必须晚于开始时间",
            LockRule.validate(once(millisAt(monday, 12, 0), millisAt(monday, 11, 0)), now),
        )
        assertEquals(
            "每天至少要选一天",
            "至少要选择一天",
            LockRule.validate(daily(9 * 60, 10 * 60, setOf()), now),
        )
        assertNull("合法倒计时应通过校验", LockRule.validate(countdown(now, 30), now))
    }

    // ---- 过期与序列化 ----

    @Test
    fun expiredOneShotRulesAreDetected() {
        val now = millisAt(monday, 10, 0)
        assertTrue(countdown(now, -5).hasExpiredAt(now))
        assertFalse(countdown(now, 5).hasExpiredAt(now))
        assertFalse("每日重复规则永不整体过期", daily(22 * 60, 7 * 60).hasExpiredAt(now))
    }

    @Test
    fun jsonRoundTripPreservesFields() {
        val rule = daily(startMinutes = 22 * 60, endMinutes = 7 * 60, days = setOf(1, 3, 5))
            .copy(label = "微信", createdAtMillis = 123456789L)
        val restored = LockRule.fromJson(JSONObject(rule.toJson().toString()))
        assertEquals(rule, restored)
    }

    @Test
    fun jsonRoundTripWithoutDays() {
        val rule = countdown(millisAt(monday, 10, 0), 60).copy(label = null)
        val restored = LockRule.fromJson(JSONObject(rule.toJson().toString()))
        assertEquals(rule, restored)
        assertNull(restored?.label)
        assertNull("未选星期时 daysOfWeek 应为 null", restored?.daysOfWeek)
    }

    @Test
    fun dartMapRoundTripPreservesFields() {
        val rule = once(millisAt(monday, 14, 0), millisAt(monday, 16, 0))
        val restored = LockRule.fromDartMap(rule.toDartMap(millisAt(monday, 15, 0), zone))
        assertEquals(rule, restored)
    }

    // ---- 规则表只增不改：锁定一经确认就不能解除、不能修改（LockRule.withAdded） ----

    @Test
    fun withAdded_addsRuleForNewApp() {
        val now = millisAt(monday, 10, 0)
        val rule = countdown(now, 60)
        assertEquals(listOf(rule), LockRule.withAdded(emptyList(), rule, now))
    }

    @Test
    fun withAdded_refusesToReplaceLiveRule() {
        val now = millisAt(monday, 10, 0)
        val existing = countdown(now, 60)
        val shorter = countdown(now, 5)
        assertNull("已锁定的应用不能被新的规则覆盖", LockRule.withAdded(listOf(existing), shorter, now + 60_000L))
    }

    @Test
    fun withAdded_refusesEvenWhenNotCurrentlyActive() {
        val now = millisAt(monday, 10, 0)
        // 每日重复的规则不到期：不在锁定时段里的时候也照样拒绝再锁。
        val evening = daily(startMinutes = 22 * 60, endMinutes = 23 * 60)
        assertNull(LockRule.withAdded(listOf(evening), countdown(now, 5), now))
        // 还没开始的“时间段”同理。
        val future = once(millisAt(monday, 20, 0), millisAt(monday, 22, 0))
        assertNull(LockRule.withAdded(listOf(future), countdown(now, 5), now))
    }

    @Test
    fun withAdded_allowsNewRuleAfterExpiry_andDropsTheExpiredOne() {
        val now = millisAt(monday, 10, 0)
        val existing = countdown(now, 60)
        val later = now + 2 * 60 * 60_000L
        val fresh = countdown(later, 30)
        // 旧规则到期后，同一个应用可以再锁；过期的规则不再留在表里。
        assertEquals(listOf(fresh), LockRule.withAdded(listOf(existing), fresh, later))
    }

    @Test
    fun withAdded_keepsOtherAppsUntouched() {
        val now = millisAt(monday, 10, 0)
        val existing = countdown(now, 60).copy(packageName = "com.other.app")
        val rule = countdown(now, 60)
        assertEquals(listOf(existing, rule), LockRule.withAdded(listOf(existing), rule, now))
    }
}
