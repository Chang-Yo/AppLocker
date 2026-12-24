package com.changyo.app_locker.core

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/** 锁定方式：倒计时 / 一次性时间段 / 每日重复时间段。 */
enum class LockMode(val wire: String) {
    COUNTDOWN("countdown"),
    ONCE("once"),
    DAILY("daily");

    companion object {
        fun fromWire(value: String?): LockMode? = entries.firstOrNull { it.wire == value }
    }
}

/**
 * 一条锁定规则：纯数据 + 纯时间函数。
 *
 * 不依赖任何 Android 类，时间计算全部通过参数传入“当前时刻”和时区，
 * 因此可以在 JVM 单元测试里直接验证（见 src/test/.../LockRuleTest.kt）。
 */
data class LockRule(
    val packageName: String,
    val mode: LockMode,
    /** 单次时间段锁定的开始时刻（毫秒时间戳）；其他模式为 0。 */
    val startAtMillis: Long,
    /** 倒计时/单次时间段锁定的结束时刻（毫秒时间戳）；DAILY 模式不用。 */
    val untilMillis: Long,
    /** DAILY 模式的开始时刻，单位：当天 0 点起的分钟数（0..1439）。 */
    val dailyStartMinutes: Int,
    /** DAILY 模式的结束时刻，单位同上；小于开始时刻表示跨过午夜。 */
    val dailyEndMinutes: Int,
    /** DAILY 模式选中的星期（1=周一 … 7=周日）；null 表示每天。 */
    val daysOfWeek: Set<Int>?,
    /** 锁定时记录的应用名称，用于拦截页显示；应用改名或卸载后仍以本机记录为准。 */
    val label: String?,
    /** 规则创建时刻（毫秒时间戳）。 */
    val createdAtMillis: Long,
) {

    /** 当前是否处于锁定中。 */
    fun isActiveAt(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): Boolean =
        activeWindowMillis(nowMillis, zone) != null

    /** 当前锁定区间的结束时刻；没有生效中的区间时返回 0。 */
    fun currentWindowEndMillis(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): Long =
        activeWindowMillis(nowMillis, zone)?.get(1) ?: 0L

    /** 下一次开始锁定的时刻；不存在将来生效的锁定（如倒计时已过期）时返回 0。 */
    fun nextStartMillis(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): Long = when (mode) {
        // 倒计时要么正在生效，要么已经过期，没有“将来才开始”的情况。
        LockMode.COUNTDOWN -> 0L
        LockMode.ONCE -> if (nowMillis < startAtMillis) startAtMillis else 0L
        LockMode.DAILY -> nextDailyStartMillis(nowMillis, zone)
    }

    /**
     * 当前生效的锁定区间 [start, end)，单位毫秒；不生效时返回 null。
     */
    fun activeWindowMillis(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): LongArray? =
        when (mode) {
            LockMode.COUNTDOWN ->
                if (nowMillis < untilMillis) longArrayOf(createdAtMillis, untilMillis) else null

            LockMode.ONCE ->
                if (nowMillis >= startAtMillis && nowMillis < untilMillis) {
                    longArrayOf(startAtMillis, untilMillis)
                } else {
                    null
                }

            LockMode.DAILY -> dailyWindowAt(nowMillis, zone)
        }

    /** 一次性锁定（倒计时/单次时间段）是否已经结束，可以清理掉了。 */
    fun hasExpiredAt(nowMillis: Long): Boolean =
        mode != LockMode.DAILY && untilMillis <= nowMillis

    private fun dailyWindowAt(nowMillis: Long, zone: ZoneId): LongArray? {
        val durationMinutes = dailyDurationMinutes()
        if (durationMinutes == 0) return null
        val today: LocalDate = Instant.ofEpochMilli(nowMillis).atZone(zone).toLocalDate()
        // 只有“今天开始的窗口”和“昨天开始、跨过午夜延续到现在”的窗口可能覆盖当前时刻。
        for (offset in longArrayOf(0L, -1L)) {
            val startDay = today.plusDays(offset)
            if (!isDaySelected(startDay)) continue
            val start = startDay.atTime(LocalTime.of(dailyStartMinutes / 60, dailyStartMinutes % 60))
                .atZone(zone)
            val startMillis = start.toInstant().toEpochMilli()
            val endMillis = startMillis + durationMinutes * 60_000L
            if (nowMillis >= startMillis && nowMillis < endMillis) {
                return longArrayOf(startMillis, endMillis)
            }
        }
        return null
    }

    private fun nextDailyStartMillis(nowMillis: Long, zone: ZoneId): Long {
        val today: LocalDate = Instant.ofEpochMilli(nowMillis).atZone(zone).toLocalDate()
        for (offset in 0L..8L) {
            val day = today.plusDays(offset)
            if (!isDaySelected(day)) continue
            val start = day.atTime(LocalTime.of(dailyStartMinutes / 60, dailyStartMinutes % 60))
                .atZone(zone)
            val startMillis = start.toInstant().toEpochMilli()
            if (startMillis > nowMillis) return startMillis
        }
        return 0L
    }

    private fun isDaySelected(date: LocalDate): Boolean =
        daysOfWeek == null || date.dayOfWeek.value in daysOfWeek

    private fun dailyDurationMinutes(): Int =
        ((dailyEndMinutes - dailyStartMinutes) + 1440) % 1440

    // ---- 序列化：本机持久化与 Dart 通道都使用同一套字段名 ----

    fun toJson(): JSONObject = JSONObject().apply {
        put("packageName", packageName)
        put("mode", mode.wire)
        put("startAtMillis", startAtMillis)
        put("untilMillis", untilMillis)
        put("dailyStartMinutes", dailyStartMinutes)
        put("dailyEndMinutes", dailyEndMinutes)
        if (daysOfWeek != null) put("daysOfWeek", JSONArray(daysOfWeek.sorted()))
        put("label", label ?: JSONObject.NULL)
        put("createdAtMillis", createdAtMillis)
    }

    /** 供 Flutter 侧展示的结构：附带按“当前时刻”算好的状态字段。 */
    fun toDartMap(nowMillis: Long, zone: ZoneId = ZoneId.systemDefault()): Map<String, Any?> = mapOf(
        "packageName" to packageName,
        "mode" to mode.wire,
        "startAtMillis" to startAtMillis,
        "untilMillis" to untilMillis,
        "dailyStartMinutes" to dailyStartMinutes,
        "dailyEndMinutes" to dailyEndMinutes,
        "daysOfWeek" to daysOfWeek?.sorted(),
        "label" to label,
        "createdAtMillis" to createdAtMillis,
        "activeNow" to isActiveAt(nowMillis, zone),
        "currentWindowEndMillis" to currentWindowEndMillis(nowMillis, zone),
        "nextStartMillis" to nextStartMillis(nowMillis, zone),
    )

    companion object {

        /** 从本机持久化的 JSON 还原；字段不完整时返回 null。 */
        fun fromJson(json: JSONObject): LockRule? {
            val packageName = json.optString("packageName", "")
            val mode = LockMode.fromWire(json.optString("mode"))
            if (packageName.isBlank() || mode == null) return null
            val days = json.optJSONArray("daysOfWeek")
                ?.let { array -> (0 until array.length()).map { array.optInt(it) } }
                ?.filter { it in 1..7 }
                ?.toSet()
            return LockRule(
                packageName = packageName,
                mode = mode,
                startAtMillis = json.optLong("startAtMillis"),
                untilMillis = json.optLong("untilMillis"),
                dailyStartMinutes = json.optInt("dailyStartMinutes"),
                dailyEndMinutes = json.optInt("dailyEndMinutes"),
                daysOfWeek = days?.takeIf { it.isNotEmpty() && it.size < 7 },
                label = if (json.isNull("label")) null else json.optString("label").takeIf { it.isNotBlank() },
                createdAtMillis = json.optLong("createdAtMillis"),
            )
        }

        /** 从 Flutter 通道传来的 Map 还原；字段不完整时返回 null。 */
        fun fromDartMap(map: Map<*, *>): LockRule? {
            val packageName = (map["packageName"] as? String)?.takeIf { it.isNotBlank() } ?: return null
            val mode = LockMode.fromWire(map["mode"] as? String) ?: return null
            val days = (map["daysOfWeek"] as? List<*>)
                ?.mapNotNull { (it as? Number)?.toInt() }
                ?.filter { it in 1..7 }
                ?.toSet()
            return LockRule(
                packageName = packageName,
                mode = mode,
                startAtMillis = (map["startAtMillis"] as? Number)?.toLong() ?: 0L,
                untilMillis = (map["untilMillis"] as? Number)?.toLong() ?: 0L,
                dailyStartMinutes = (map["dailyStartMinutes"] as? Number)?.toInt() ?: 0,
                dailyEndMinutes = (map["dailyEndMinutes"] as? Number)?.toInt() ?: 0,
                daysOfWeek = days?.takeIf { it.isNotEmpty() && it.size < 7 },
                label = (map["label"] as? String)?.takeIf { it.isNotBlank() },
                createdAtMillis = (map["createdAtMillis"] as? Number)?.toLong() ?: 0L,
            )
        }

        /**
         * 校验规则是否自洽。合法返回 null，否则返回给用户看的错误说明。
         */
        fun validate(rule: LockRule, nowMillis: Long): String? = when (rule.mode) {
            LockMode.COUNTDOWN ->
                if (rule.untilMillis <= nowMillis) "倒计时结束时间必须晚于当前时间" else null

            LockMode.ONCE -> when {
                rule.startAtMillis >= rule.untilMillis -> "结束时间必须晚于开始时间"
                rule.untilMillis <= nowMillis -> "结束时间必须晚于当前时间"
                else -> null
            }

            LockMode.DAILY -> when {
                rule.dailyStartMinutes !in 0..1439 || rule.dailyEndMinutes !in 0..1439 ->
                    "时刻取值非法"

                rule.dailyStartMinutes == rule.dailyEndMinutes ->
                    "开始和结束时刻不能相同"

                rule.daysOfWeek != null && rule.daysOfWeek.isEmpty() ->
                    "至少要选择一天"

                else -> null
            }
        }

        /**
         * 把 [rule] 加进规则表 [rules]，返回新的规则表；这个应用已经有没到期的规则时返回 null，原表不动。
         *
         * 规则表只有“新增”这一种写法，没有“删除”和“覆盖”：锁定一经确认就不能解除、不能修改，
         * 只能等它到期，或者卸载 AppLocker。一次性锁定到期后在这里顺手清掉，之后这个应用才能再次被锁定；
         * “每日重复”的规则不到期，所以设过之后一直拒绝再锁。
         */
        fun withAdded(rules: List<LockRule>, rule: LockRule, nowMillis: Long): List<LockRule>? {
            val live = rules.filterNot { it.hasExpiredAt(nowMillis) }
            if (live.any { it.packageName == rule.packageName }) return null
            return live + rule
        }
    }
}
