import 'dart:math';
import 'dart:typed_data';

/// 反馈类型。name 会原样写给服务器（bug / suggestion / other）。
enum FeedbackType {
  bug('问题反馈'),
  suggestion('功能建议'),
  other('其他');

  const FeedbackType(this.label);

  final String label;
}

/// 反馈的处理状态。
enum FeedbackStatus {
  pending('待处理'),
  processing('处理中'),
  resolved('已处理');

  const FeedbackStatus(this.label);

  final String label;
}

/// 准备上传的一张截图。
class FeedbackDraftImage {
  const FeedbackDraftImage({
    required this.bytes,
    required this.mimeType,
    required this.name,
  });

  final Uint8List bytes;
  final String mimeType;
  final String name;
}

/// 本机保存的一条反馈记录。正文、回复等都以本机这份为准，服务器只同步状态和回复。
class FeedbackRecord {
  const FeedbackRecord({
    required this.id,
    required this.receipt,
    required this.type,
    required this.content,
    required this.contact,
    required this.images,
    required this.createdAt,
    required this.status,
    required this.reply,
    required this.replyUpdatedAt,
    required this.replyReadAt,
  });

  /// 服务器分配的编号（后台显示为 #id）。
  final int id;

  /// 随机回执：只凭它向服务器查询状态，不在界面里展示。
  final String receipt;

  final FeedbackType type;
  final String content;
  final String contact;

  /// 提交时附带的截图张数。
  final int images;

  /// 提交时间（毫秒时间戳）。
  final int createdAt;

  final FeedbackStatus status;

  /// 开发者回复，空字符串表示还没有回复。
  final String reply;

  /// 回复最后修改时间（毫秒时间戳），没有回复时为 0。
  final int replyUpdatedAt;

  /// 本机读到这条回复的时间（毫秒时间戳），用于判断有没有未读回复。
  final int replyReadAt;

  bool get hasReply => reply.isNotEmpty;

  bool get hasUnreadReply => hasReply && replyUpdatedAt > replyReadAt;

  FeedbackRecord copyWith({
    FeedbackType? type,
    String? content,
    String? contact,
    int? images,
    FeedbackStatus? status,
    String? reply,
    int? replyUpdatedAt,
    int? replyReadAt,
  }) {
    return FeedbackRecord(
      id: id,
      receipt: receipt,
      type: type ?? this.type,
      content: content ?? this.content,
      contact: contact ?? this.contact,
      images: images ?? this.images,
      createdAt: createdAt,
      status: status ?? this.status,
      reply: reply ?? this.reply,
      replyUpdatedAt: replyUpdatedAt ?? this.replyUpdatedAt,
      replyReadAt: replyReadAt ?? this.replyReadAt,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'receipt': receipt,
        'type': type.name,
        'content': content,
        'contact': contact,
        'images': images,
        'createdAt': createdAt,
        'status': status.name,
        'reply': reply,
        'replyUpdatedAt': replyUpdatedAt,
        'replyReadAt': replyReadAt,
      };

  static FeedbackRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = _int(value['id']);
    final receipt = value['receipt'];
    final content = value['content'];
    if (id == null || id <= 0 || receipt is! String || receipt.isEmpty || content is! String) {
      return null;
    }
    return FeedbackRecord(
      id: id,
      receipt: receipt,
      type: _typeFromName(value['type']),
      content: content,
      contact: value['contact'] is String ? value['contact'] as String : '',
      images: _int(value['images']) ?? 0,
      createdAt: _int(value['createdAt']) ?? 0,
      status: _statusFromName(value['status']),
      reply: value['reply'] is String ? value['reply'] as String : '',
      replyUpdatedAt: _int(value['replyUpdatedAt']) ?? 0,
      replyReadAt: _int(value['replyReadAt']) ?? 0,
    );
  }
}

/// 服务器 /api/feedback/status 返回的一条状态。
class FeedbackStatusUpdate {
  const FeedbackStatusUpdate({
    required this.id,
    required this.status,
    required this.reply,
    required this.replyUpdatedAt,
  });

  final int id;
  final FeedbackStatus status;
  final String reply;
  final int replyUpdatedAt;

  static FeedbackStatusUpdate? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = _int(value['id']);
    if (id == null || id <= 0) return null;
    return FeedbackStatusUpdate(
      id: id,
      status: _statusFromName(value['status']),
      reply: value['reply'] is String ? value['reply'] as String : '',
      replyUpdatedAt: _int(value['reply_updated_at']) ?? 0,
    );
  }
}

/// 生成一个随机的 UUID v4 回执（和服务器校验的格式一致）。
String newFeedbackReceipt() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// 根据文件头识别支持的图片格式，不认识的返回 null。
String? detectImageMimeType(Uint8List bytes) {
  if (bytes.length >= 4 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

int? _int(Object? value) => value is num ? value.toInt() : null;

FeedbackType _typeFromName(Object? value) {
  for (final type in FeedbackType.values) {
    if (type.name == value) return type;
  }
  return FeedbackType.other;
}

FeedbackStatus _statusFromName(Object? value) {
  for (final status in FeedbackStatus.values) {
    if (status.name == value) return status;
  }
  return FeedbackStatus.pending;
}
