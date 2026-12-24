import 'package:app_locker/src/data/feedback_api.dart';
import 'package:app_locker/src/data/feedback_models.dart';

class FakeSubmission {
  const FakeSubmission(
    this.receipt,
    this.type,
    this.content,
    this.contact,
    this.images,
  );

  final String receipt;
  final FeedbackType type;
  final String content;
  final String contact;
  final List<FeedbackDraftImage> images;
}

/// 不联网的反馈接口假实现，供控制器和界面测试使用。
class FakeFeedbackApi extends FeedbackApi {
  FakeFeedbackApi() : super(baseUrl: 'http://127.0.0.1:1');

  int nextId = 101;
  bool failOnce = false;
  int statusCalls = 0;
  List<FeedbackStatusUpdate> updates = const [];
  final List<FakeSubmission> submissions = [];

  @override
  Future<int> submit({
    required String receipt,
    required FeedbackType type,
    required String content,
    required String contact,
    required String appVersion,
    required String os,
    required List<FeedbackDraftImage> images,
  }) async {
    submissions.add(FakeSubmission(receipt, type, content, contact, images));
    if (failOnce) {
      failOnce = false;
      throw const FeedbackException('网络连接失败，请检查网络后重试');
    }
    return nextId++;
  }

  @override
  Future<List<FeedbackStatusUpdate>> statuses(List<String> receipts) async {
    statusCalls++;
    return updates;
  }
}
