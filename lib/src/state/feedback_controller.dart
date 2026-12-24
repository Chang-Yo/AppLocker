import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/feedback_api.dart';
import '../data/feedback_models.dart';
import '../data/feedback_store.dart';
import '../data/platform/locker_api.dart';

/// 反馈状态：本机的反馈记录、服务器上的处理状态和开发者回复。
///
/// 历史记录保存在本机（和 Dela 的做法一致）；服务器只按回执返回状态和回复。
class FeedbackController extends ChangeNotifier {
  FeedbackController(
    this._api, {
    FeedbackApi? client,
    FeedbackStore? store,
  })  : _client = client ?? FeedbackApi(),
        _store = store ?? PreferencesFeedbackStore();

  final LockerApi _api;
  final FeedbackApi _client;
  final FeedbackStore _store;

  List<FeedbackRecord> _records = [];
  bool _loaded = false;
  bool _checking = false;
  String _lastError = '';
  Future<void>? _loading;
  String _appVersion = '';
  String _osVersion = '';
  bool _deviceInfoLoaded = false;
  String? _lastSignature;
  String? _lastReceipt;

  List<FeedbackRecord> get records => List.unmodifiable(_records);

  bool get loaded => _loaded;

  bool get checking => _checking;

  /// 最近一次刷新状态失败的原因；成功后清空。
  String get lastError => _lastError;

  bool get hasUnreadReply => _records.any((record) => record.hasUnreadReply);

  int get unreadReplyCount => _records.where((record) => record.hasUnreadReply).length;

  /// 读取本机保存的反馈记录。只在首次调用时真正读取。
  Future<void> load() => _ensureLoaded();

  Future<void> _ensureLoaded() {
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      _records = await _store.load();
    } catch (_) {
      _records = [];
    }
    _loaded = true;
    notifyListeners();
  }

  /// 向服务器查询本机所有反馈的状态和回复；有新回复时通知界面刷新。
  Future<void> refreshStatus() async {
    await _ensureLoaded();
    if (_checking || _records.isEmpty) return;
    _checking = true;
    notifyListeners();
    try {
      final receipts = _records.map((record) => record.receipt).toList();
      for (var start = 0; start < receipts.length; start += 50) {
        final batch = receipts.sublist(start, min(start + 50, receipts.length));
        final updates = await _client.statuses(batch);
        final byId = {for (final update in updates) update.id: update};
        var changed = false;
        final next = _records.map((record) {
          final update = byId[record.id];
          if (update == null) return record;
          if (update.status == record.status &&
              update.reply == record.reply &&
              update.replyUpdatedAt == record.replyUpdatedAt) {
            return record;
          }
          changed = true;
          return record.copyWith(
            status: update.status,
            reply: update.reply,
            replyUpdatedAt: update.replyUpdatedAt,
          );
        }).toList();
        if (changed) {
          _records = next;
          await _saveQuietly();
        }
      }
      _lastError = '';
    } on FeedbackException catch (error) {
      _lastError = error.message;
    } catch (_) {
      _lastError = '网络连接失败';
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  /// 提交一条反馈；成功后会立刻出现在本机历史记录里。
  ///
  /// 同一份内容重试时沿用同一个回执，网络超时后重点提交不会生成两条反馈。
  Future<int> submit({
    required FeedbackType type,
    required String content,
    required String contact,
    required List<FeedbackDraftImage> images,
  }) async {
    await _ensureLoaded();
    final trimmedContent = content.trim();
    final trimmedContact = contact.trim();
    if (trimmedContent.isEmpty) {
      throw const FeedbackException('请填写反馈内容');
    }
    if (trimmedContent.length > 2000) {
      throw const FeedbackException('反馈内容最多 2000 字');
    }
    if (images.length > 3) {
      throw const FeedbackException('最多上传 3 张截图');
    }

    final signature = _signature(type, trimmedContent, trimmedContact, images);
    final receipt =
        signature == _lastSignature && _lastReceipt != null ? _lastReceipt! : newFeedbackReceipt();
    _lastSignature = signature;
    _lastReceipt = receipt;

    await _loadDeviceInfo();
    final id = await _client.submit(
      receipt: receipt,
      type: type,
      content: trimmedContent,
      contact: trimmedContact,
      appVersion: _appVersion,
      os: _osVersion.isEmpty ? 'Android' : _osVersion,
      images: images,
    );

    final existingIndex = _records.indexWhere((record) => record.receipt == receipt);
    if (existingIndex >= 0) {
      _records[existingIndex] = _records[existingIndex].copyWith(
        type: type,
        content: trimmedContent,
        contact: trimmedContact,
        images: images.length,
      );
    } else {
      _records = [
        FeedbackRecord(
          id: id,
          receipt: receipt,
          type: type,
          content: trimmedContent,
          contact: trimmedContact,
          images: images.length,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          status: FeedbackStatus.pending,
          reply: '',
          replyUpdatedAt: 0,
          replyReadAt: 0,
        ),
        ..._records,
      ];
    }
    _lastSignature = null;
    _lastReceipt = null;
    await _saveQuietly();
    notifyListeners();
    return id;
  }

  /// 用户展开了某条反馈并看到了回复：把这条回复记成已读。
  Future<void> markReplyRead(int id) async {
    final index = _records.indexWhere((record) => record.id == id);
    if (index < 0) return;
    final record = _records[index];
    if (!record.hasUnreadReply) return;
    final next = List.of(_records);
    next[index] = record.copyWith(replyReadAt: record.replyUpdatedAt);
    _records = next;
    await _saveQuietly();
    notifyListeners();
  }

  Future<void> _saveQuietly() async {
    try {
      await _store.save(_records);
    } catch (_) {
      // 本机存不进去不影响这次操作，内存里的记录仍然有效。
    }
  }

  Future<void> _loadDeviceInfo() async {
    if (_deviceInfoLoaded) return;
    _deviceInfoLoaded = true;
    try {
      _appVersion = await _api.currentVersion();
    } catch (_) {
      _appVersion = '';
    }
    try {
      _osVersion = await _api.osVersion();
    } catch (_) {
      _osVersion = '';
    }
  }

  String _signature(
    FeedbackType type,
    String content,
    String contact,
    List<FeedbackDraftImage> images,
  ) {
    final imagePart = images
        .map((image) => '${image.bytes.length}:${_hashBytes(image.bytes)}')
        .join(',');
    return '${type.name}\u0000$content\u0000$contact\u0000$imagePart';
  }

  int _hashBytes(Uint8List bytes) {
    var hash = 0x811c9dc5;
    for (final byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }
}
