import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'feedback_models.dart';

/// 本机反馈记录的存取。
abstract interface class FeedbackStore {
  Future<List<FeedbackRecord>> load();

  Future<void> save(List<FeedbackRecord> records);
}

/// 用 SharedPreferences 保存一小段 JSON：反馈数量不多，不需要数据库。
class PreferencesFeedbackStore implements FeedbackStore {
  static const _key = 'applocker-feedback-history';

  @override
  Future<List<FeedbackRecord>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.map(FeedbackRecord.fromJson).whereType<FeedbackRecord>().toList();
    } catch (_) {
      // 记录损坏或读不到时当作空历史，不影响提交新反馈。
      return [];
    }
  }

  @override
  Future<void> save(List<FeedbackRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(records.map((r) => r.toJson()).toList()));
  }
}

/// 测试和本地临时场景用的内存存储。
class MemoryFeedbackStore implements FeedbackStore {
  List<FeedbackRecord> _records = [];

  @override
  Future<List<FeedbackRecord>> load() async => List.of(_records);

  @override
  Future<void> save(List<FeedbackRecord> records) async {
    _records = List.of(records);
  }
}
