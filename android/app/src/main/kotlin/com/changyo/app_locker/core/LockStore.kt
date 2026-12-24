package com.changyo.app_locker.core

import android.content.Context
import org.json.JSONArray
import java.util.concurrent.CopyOnWriteArrayList

/**
 * 锁定规则的唯一持久化位置（本机 SharedPreferences）。
 *
 * 无障碍服务和 Flutter 界面都通过这里读写同一份数据：
 * - 记录按“包名”保存，应用被卸载、重装后规则仍然存在；
 * - 规则只能新增，不能删除、不能覆盖——锁定一经确认，只能等它到期或卸载 AppLocker；
 * - 倒计时/单次时间段过期后自动清理（下一次读写时顺手删掉）；
 * - 解析好的规则留在内存里（[cached]），磁盘内容只在变化时重新解析——
 *   无障碍服务每收到一次窗口切换事件都要查一遍规则，不能每次都去解析 JSON；
 * - 规则一变就通知 [addListener] 登记的监听者，无障碍服务靠它立刻重新判断
 *   “当前前台应用要不要拦”，不用等下一次事件。
 */
class LockStore private constructor(context: Context) {

    private val appContext = context.applicationContext

    private val prefs = appContext
        .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /** 读写共用一个锁，避免无障碍服务线程和界面线程同时改文件。 */
    private val guard = Any()

    /** 已解析的规则；只在 [guard] 内读写。null 表示还没从磁盘读过。 */
    private var cached: List<LockRule>? = null

    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    fun addListener(listener: () -> Unit) {
        listeners.addIfAbsent(listener)
    }

    fun removeListener(listener: () -> Unit) {
        listeners.remove(listener)
    }

    fun all(nowMillis: Long): List<LockRule> = synchronized(guard) { pruneExpired(nowMillis) }

    /** 某应用当前正在生效的规则；没有或未生效时返回 null。 */
    fun findActive(packageName: String, nowMillis: Long): LockRule? = synchronized(guard) {
        pruneExpired(nowMillis).firstOrNull { it.packageName == packageName && it.isActiveAt(nowMillis) }
    }

    /**
     * 新增一条规则并返回它。这个应用已经有没到期的规则时返回 null，什么都不改。
     *
     * 这是本类唯一的写入口：规则不能删除、不能覆盖，到期由 [pruneExpired] 自动清理。
     * 判断在 [LockRule.withAdded] 里，有单元测试。
     */
    fun add(rule: LockRule): LockRule? {
        val merged = synchronized(guard) {
            LockRule.withAdded(rules(), rule, System.currentTimeMillis())?.also { save(it) }
        }
        if (merged == null) return null
        notifyChanged()
        // 用户确认了一条新的锁定：当天算使用过上锁功能（匿名统计，可在关于页底部关闭）。
        ActivityStats.reportActive(appContext)
        return rule
    }

    /** 最近一次“某个锁定开始或结束”的时刻；没有将来的边界时返回 0。 */
    fun nextBoundaryMillis(nowMillis: Long): Long = synchronized(guard) {
        pruneExpired(nowMillis)
            .flatMap { rule -> listOf(rule.nextStartMillis(nowMillis), rule.currentWindowEndMillis(nowMillis)) }
            .filter { it > nowMillis }
            .minOrNull() ?: 0L
    }

    private fun rules(): List<LockRule> = cached ?: load().also { cached = it }

    /** 清掉已经结束的一次性锁定；有变化时写回磁盘。调用方必须持有 [guard]。 */
    private fun pruneExpired(nowMillis: Long): List<LockRule> {
        val rules = rules()
        val kept = rules.filterNot { it.hasExpiredAt(nowMillis) }
        if (kept.size != rules.size) save(kept)
        return kept
    }

    private fun load(): List<LockRule> {
        val raw = prefs.getString(KEY_RULES, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            (0 until array.length()).mapNotNull { index ->
                array.optJSONObject(index)?.let(LockRule::fromJson)
            }
        } catch (_: Exception) {
            // 数据损坏时宁可从空开始，也不要让服务崩溃。
            emptyList()
        }
    }

    /** 更新内存缓存并写回磁盘。调用方必须持有 [guard]。 */
    private fun save(rules: List<LockRule>) {
        cached = rules
        val array = JSONArray()
        rules.forEach { array.put(it.toJson()) }
        prefs.edit().putString(KEY_RULES, array.toString()).apply()
    }

    private fun notifyChanged() {
        listeners.forEach { it() }
    }

    companion object {
        private const val PREFS_NAME = "app_locker_store"
        private const val KEY_RULES = "rules_v1"

        @Volatile
        private var instance: LockStore? = null

        fun get(context: Context): LockStore =
            instance ?: synchronized(this) {
                instance ?: LockStore(context).also { instance = it }
            }
    }
}
