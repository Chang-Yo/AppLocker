import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/constants.dart';
import 'feedback_models.dart';

/// 反馈请求失败时抛出的异常，消息可以直接展示给用户。
class FeedbackException implements Exception {
  const FeedbackException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 和 applocker.changyo.me 的反馈接口通信：提交反馈、按回执查询状态和回复。
class FeedbackApi {
  FeedbackApi({
    String baseUrl = feedbackBaseUrl,
    this.timeout = const Duration(seconds: 20),
  }) : baseUri = Uri.parse(baseUrl);

  final Uri baseUri;
  final Duration timeout;

  HttpClient _newClient() => HttpClient()..connectionTimeout = timeout;

  /// 提交一条反馈。同一条反馈用同一个 [receipt] 重试时，服务器返回同一个编号。
  Future<int> submit({
    required String receipt,
    required FeedbackType type,
    required String content,
    required String contact,
    required String appVersion,
    required String os,
    required List<FeedbackDraftImage> images,
  }) async {
    final boundary = '----AppLockerFeedback${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);
    void addField(String name, String value) {
      body.add(utf8.encode('--$boundary\r\n'));
      body.add(utf8.encode('Content-Disposition: form-data; name="$name"\r\n\r\n'));
      body.add(utf8.encode(value));
      body.add(utf8.encode('\r\n'));
    }

    void addFile(String name, FeedbackDraftImage image) {
      final extension = switch (image.mimeType) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => 'jpg',
      };
      body.add(utf8.encode('--$boundary\r\n'));
      body.add(utf8.encode(
        'Content-Disposition: form-data; name="$name"; filename="screenshot.$extension"\r\n'
        'Content-Type: ${image.mimeType}\r\n\r\n',
      ));
      body.add(image.bytes);
      body.add(utf8.encode('\r\n'));
    }

    addField(
      'data',
      jsonEncode({
        'receipt': receipt,
        'type': type.name,
        'content': content,
        'contact': contact,
        'app_version': appVersion,
        'os': os,
      }),
    );
    for (final image in images) {
      addFile('image', image);
    }
    body.add(utf8.encode('--$boundary--\r\n'));
    final bytes = body.takeBytes();

    final client = _newClient();
    try {
      final request = await client
          .postUrl(baseUri.resolve('/api/feedback'))
          .timeout(timeout);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/form-data; boundary=$boundary',
      );
      request.headers.set('X-AppLocker-Feedback', '1');
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode != HttpStatus.created && response.statusCode != HttpStatus.ok) {
        throw _statusError(response, text);
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map || decoded['id'] is! num) {
        throw const FeedbackException('服务器返回的内容格式不对');
      }
      return (decoded['id'] as num).toInt();
    } on FeedbackException {
      rethrow;
    } on FormatException {
      throw const FeedbackException('服务器返回的内容格式不对');
    } on IOException {
      throw const FeedbackException('网络连接失败，请检查网络后重试');
    } on TimeoutException {
      throw const FeedbackException('网络连接超时，请稍后重试');
    } finally {
      client.close(force: true);
    }
  }

  /// 批量查询回执对应的处理状态和回复，最多 50 个回执一批。
  Future<List<FeedbackStatusUpdate>> statuses(List<String> receipts) async {
    final payload = utf8.encode(jsonEncode(receipts));
    final client = _newClient();
    try {
      final request = await client
          .postUrl(baseUri.resolve('/api/feedback/status'))
          .timeout(timeout);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set('X-AppLocker-Feedback', '1');
      request.contentLength = payload.length;
      request.add(payload);
      final response = await request.close().timeout(timeout);
      final text = await utf8.decoder.bind(response).join().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw _statusError(response, text);
      }
      final decoded = jsonDecode(text);
      if (decoded is! List) {
        throw const FeedbackException('服务器返回的内容格式不对');
      }
      return decoded
          .map(FeedbackStatusUpdate.fromJson)
          .whereType<FeedbackStatusUpdate>()
          .toList();
    } on FeedbackException {
      rethrow;
    } on FormatException {
      throw const FeedbackException('服务器返回的内容格式不对');
    } on IOException {
      throw const FeedbackException('网络连接失败，请检查网络后重试');
    } on TimeoutException {
      throw const FeedbackException('网络连接超时，请稍后重试');
    } finally {
      client.close(force: true);
    }
  }

  FeedbackException _statusError(HttpClientResponse response, String body) {
    if (response.statusCode == HttpStatus.tooManyRequests) {
      final retry = int.tryParse(response.headers.value(HttpHeaders.retryAfterHeader) ?? '');
      final minutes = retry != null && retry > 0 ? (retry / 60).ceil() : 1;
      return FeedbackException('操作太频繁，请 $minutes 分钟后再试');
    }
    if (response.statusCode == 422 || response.statusCode == 413) {
      return const FeedbackException('内容或截图不符合要求，请检查后再试');
    }
    return FeedbackException('服务器返回 ${response.statusCode}');
  }
}
