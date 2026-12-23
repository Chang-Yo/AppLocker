package com.changyo.app_locker.core

import android.content.Context
import org.json.JSONArray

/**
 * 锁定规则的唯一持久化位置（本机 SharedPreferences）。
 *
 * 无障碍服务和 Flutter 界面都通过这里读写同一份数据：
 * - 记录按“包名”保存，应用被卸载、重装后规则仍然存在；
 * - 倒计时/单次时间段过期后自动清理（下一次读写时顺手删掉）。
 */
class LockStore private constructor(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    /** 读写共用一个锁，避免无障碍服务线程和界面线程同时改文件。 */
    private val guard = Any()

    fun all(nowMillis: Long): List<LockRule> = synchronized(guard) {
        val rules = load()
        val kept = rules.filterNot { it.hasExpiredAt(nowMillis) }
        if (kept.size != rules.size) save(kept)
        kept
    }

    /** 某应用当前正在生效的规则；没有或未生效时返回 null。 */
    fun findActive(packageName: String, nowMillis: Long): LockRule? = synchronized(guard) {
        val rules = load()
        val kept = rules.filterNot { it.hasExpiredAt(nowMillis) }
        if (kept.size != rules.size) save(kept)
        kept.firstOrNull { it.packageName == packageName && it.isActiveAt(nowMillis) }
    }

    fun upsert(rule: LockRule): LockRule = synchronized(guard) {
        val rules = load().toMutableList()
        rules.removeAll { it.packageName == rule.packageName }
        rules.add(rule)
        save(rules)
        rule
    }

    fun remove(packageName: String): Boolean = synchronized(guard) {
        val rules = load().toMutableList()
        val removed = rules.removeAll { it.packageName == packageName }
        if (removed) save(rules)
        removed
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

    private fun save(rules: List<LockRule>) {
        val array = JSONArray()
        rules.forEach { array.put(it.toJson()) }
        prefs.edit().putString(KEY_RULES, array.toString()).apply()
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
