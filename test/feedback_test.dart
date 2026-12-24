import 'dart:convert';
import 'dart:io';

import 'package:app_locker/src/data/feedback_api.dart';
import 'package:app_locker/src/data/feedback_models.dart';
import 'package:app_locker/src/data/feedback_store.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/feedback/feedback_sheet.dart';
import 'package:app_locker/src/features/home/home_screen.dart';
import 'package:app_locker/src/state/apps_controller.dart';
import 'package:app_locker/src/state/feedback_controller.dart';
import 'package:app_locker/src/state/lock_controller.dart';
import 'package:app_locker/src/state/permission_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/fake_feedback_api.dart';

final _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;

  setUp(() {
    HttpOverrides.global = null;
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/updates'),
      (call) async {
        switch (call.method) {
          case 'version':
            return '1.0.0';
          case 'osVersion':
            return 'Android 15';
          default:
            return null;
        }
      },
    );
  });

  group('反馈数据', () {
    test('回执是合法的 UUID v4', () {
      final receipt = newFeedbackReceipt();
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(receipt),
        isTrue,
      );
      expect(newFeedbackReceipt(), isNot(receipt));
    });

    test('识别常见截图格式，拒绝其它文件', () {
      expect(detectImageMimeType(_jpeg), 'image/jpeg');
      expect(
        detectImageMimeType(Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
        'image/png',
      );
      expect(
        detectImageMimeType(Uint8List.fromList(
          [0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50],
        )),
        'image/webp',
      );
      expect(detectImageMimeType(Uint8List.fromList(utf8.encode('text'))), isNull);
    });

    test('记录能完整地写入和读出 JSON', () {
      final record = FeedbackRecord(
        id: 123,
        receipt: newFeedbackReceipt(),
        type: FeedbackType.suggestion,
        content: '希望加个功能',
        contact: 'a@b.c',
        images: 2,
        createdAt: 1700000000000,
        status: FeedbackStatus.processing,
        reply: '收到，会考虑',
        replyUpdatedAt: 1700000001000,
        replyReadAt: 0,
      );
      final restored = FeedbackRecord.fromJson(record.toJson())!;
      expect(restored.id, record.id);
      expect(restored.type, FeedbackType.suggestion);
      expect(restored.status, FeedbackStatus.processing);
      expect(restored.reply, '收到，会考虑');
      expect(restored.hasUnreadReply, isTrue);
      expect(restored.copyWith(replyReadAt: restored.replyUpdatedAt).hasUnreadReply, isFalse);
    });
  });

  group('反馈接口（真实 HTTP）', () {
    late HttpServer server;
    late int responseId;
    late int statusCode;
    late int statusResponseCode;
    late Map<String, String> extraHeaders;
    late String statusBody;
    String? submittedData;
    int submittedImages = 0;
    String? requestClientHeader;
    String? requestContentType;
    int? requestContentLength;

    setUp(() async {
      responseId = 321;
      statusCode = 201;
      statusResponseCode = 200;
      extraHeaders = {};
      statusBody = '[]';
      submittedData = null;
      submittedImages = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final bytes = await request.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
        final response = request.response;
        for (final entry in extraHeaders.entries) {
          response.headers.set(entry.key, entry.value);
        }
        if (request.uri.path == '/api/feedback') {
          requestClientHeader = request.headers.value('x-applocker-feedback');
          requestContentType = request.headers.value('content-type');
          requestContentLength = request.headers.contentLength;
          final raw = latin1.decode(bytes);
          final header = raw.indexOf('name="data"');
          final start = raw.indexOf('\r\n\r\n', header) + 4;
          final end = raw.indexOf('\r\n--', start);
          submittedData = utf8.decode(bytes.sublist(start, end));
          submittedImages = 'name="image"'.allMatches(raw).length;
          response.statusCode = statusCode;
          response.headers.contentType = ContentType.json;
          response.write(jsonEncode({'id': responseId}));
        } else if (request.uri.path == '/api/feedback/status') {
          response.statusCode = statusResponseCode;
          response.headers.contentType = ContentType.json;
          response.write(statusBody);
        } else {
          response.statusCode = 404;
        }
        await response.close();
      });
    });

    tearDown(() async => server.close(force: true));

    test('multipart 提交带上类型、内容和截图', () async {
      final api = FeedbackApi(baseUrl: 'http://127.0.0.1:${server.port}');
      final id = await api.submit(
        receipt: newFeedbackReceipt(),
        type: FeedbackType.suggestion,
        content: '希望增加导出',
        contact: 'me@example.invalid',
        appVersion: '1.0.0',
        os: 'Android 15',
        images: [
          FeedbackDraftImage(bytes: _jpeg, mimeType: 'image/jpeg', name: 'a.jpg'),
          FeedbackDraftImage(bytes: _jpeg, mimeType: 'image/jpeg', name: 'b.jpg'),
        ],
      );
      expect(id, 321);
      expect(requestClientHeader, '1');
      expect(requestContentType, startsWith('multipart/form-data; boundary='));
      expect(requestContentLength, greaterThan(0));
      expect(submittedImages, 2);
      final data = jsonDecode(submittedData!) as Map<String, dynamic>;
      expect(data['type'], 'suggestion');
      expect(data['content'], '希望增加导出');
      expect(data['contact'], 'me@example.invalid');
      expect(data['app_version'], '1.0.0');
      expect(data['os'], 'Android 15');
    });

    test('解析状态回复，并把 429 / 422 转成用户能看懂的提示', () async {
      final api = FeedbackApi(baseUrl: 'http://127.0.0.1:${server.port}');
      statusBody = jsonEncode([
        {'id': 321, 'status': 'resolved', 'reply': '已修复', 'reply_updated_at': 9000},
        {'id': 322, 'status': 'pending', 'reply': '', 'reply_updated_at': 0},
      ]);
      final updates = await api.statuses(['a', 'b']);
      expect(updates.length, 2);
      expect(updates.first.status, FeedbackStatus.resolved);
      expect(updates.first.reply, '已修复');
      expect(updates.first.replyUpdatedAt, 9000);

      statusResponseCode = 429;
      extraHeaders = {'retry-after': '120'};
      await expectLater(
        api.statuses(['a']),
        throwsA(isA<FeedbackException>().having((e) => e.message, 'message', contains('2 分钟'))),
      );
      statusResponseCode = 200;
      extraHeaders = {};
      statusCode = 422;
      await expectLater(
        api.submit(
          receipt: newFeedbackReceipt(),
          type: FeedbackType.other,
          content: 'x',
          contact: '',
          appVersion: '1.0.0',
          os: 'Android 15',
          images: [],
        ),
        throwsA(isA<FeedbackException>().having((e) => e.message, 'message', contains('不符合要求'))),
      );
    });
  });

  group('FeedbackController', () {
    late FakeFeedbackApi api;
    late MemoryFeedbackStore store;
    late FeedbackController controller;

    setUp(() {
      api = FakeFeedbackApi();
      store = MemoryFeedbackStore();
      controller = FeedbackController(LockerApi(), client: api, store: store);
    });

    test('提交成功会记到历史；失败重试沿用同一个回执', () async {
      await controller.load();
      api.failOnce = true;
      final image = FeedbackDraftImage(bytes: _jpeg, mimeType: 'image/jpeg', name: 'a.jpg');
      await expectLater(
        controller.submit(
          type: FeedbackType.bug,
          content: ' 锁定面板打不开 ',
          contact: ' me@example.invalid ',
          images: [image],
        ),
        throwsA(isA<FeedbackException>()),
      );
      final firstReceipt = api.submissions.single.receipt;
      expect(controller.records, isEmpty);

      final id = await controller.submit(
        type: FeedbackType.bug,
        content: '锁定面板打不开',
        contact: 'me@example.invalid',
        images: [image],
      );
      expect(id, 101);
      expect(api.submissions.length, 2);
      expect(api.submissions.last.receipt, firstReceipt);
      expect(api.submissions.last.content, '锁定面板打不开');
      expect(api.submissions.last.images.length, 1);
      expect(controller.records.single.id, 101);
      expect(controller.records.single.status, FeedbackStatus.pending);

      final reloaded = FeedbackController(LockerApi(), client: api, store: store);
      await reloaded.load();
      expect(reloaded.records.single.id, 101);
      expect(reloaded.records.single.receipt, firstReceipt);
    });

    test('最多 3 张截图，超过时直接拒绝', () async {
      await controller.load();
      final images = List.generate(
        4,
        (i) => FeedbackDraftImage(bytes: _jpeg, mimeType: 'image/jpeg', name: '$i.jpg'),
      );
      await expectLater(
        controller.submit(type: FeedbackType.other, content: '测试', contact: '', images: images),
        throwsA(isA<FeedbackException>().having((e) => e.message, 'message', contains('3 张'))),
      );
      expect(api.submissions, isEmpty);
      expect(controller.records, isEmpty);
    });

    test('查询到回复时标记未读；展开后记为已读并保存', () async {
      await controller.load();
      await controller.submit(
        type: FeedbackType.suggestion,
        content: '建议',
        contact: '',
        images: const [],
      );
      api.updates = const [
        FeedbackStatusUpdate(
          id: 101,
          status: FeedbackStatus.resolved,
          reply: '已经加上',
          replyUpdatedAt: 5000,
        ),
      ];
      await controller.refreshStatus();
      expect(controller.hasUnreadReply, isTrue);
      expect(controller.unreadReplyCount, 1);
      expect(controller.records.single.status, FeedbackStatus.resolved);
      expect(controller.records.single.reply, '已经加上');

      await controller.markReplyRead(101);
      expect(controller.hasUnreadReply, isFalse);
      final reloaded = FeedbackController(LockerApi(), client: api, store: store);
      await reloaded.load();
      expect(reloaded.hasUnreadReply, isFalse);
      expect(reloaded.records.single.replyReadAt, 5000);
    });

    test('没有本机记录时不联网查询状态', () async {
      await controller.load();
      await controller.refreshStatus();
      expect(api.statusCalls, 0);
    });
  });

  group('反馈界面', () {
    testWidgets('填写内容提交后切到反馈记录并显示新记录', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = FakeFeedbackApi();
      final controller = FeedbackController(
        LockerApi(),
        client: api,
        store: MemoryFeedbackStore(),
      );
      await controller.load();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: Scaffold(body: FeedbackSheet())),
        ),
      );
      await tester.tap(find.text('功能建议'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, '希望锁定前可以再确认一次');
      await tester.ensureVisible(find.widgetWithText(FilledButton, '提交'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '提交'));
      await tester.pumpAndSettle();

      expect(api.submissions.single.type, FeedbackType.suggestion);
      expect(api.submissions.single.content, '希望锁定前可以再确认一次');
      expect(find.text('反馈记录'), findsOneWidget);
      expect(find.textContaining('反馈 #101 已提交'), findsOneWidget);
      expect(find.text('#101'), findsOneWidget);
      await tester.tap(find.text('#101'));
      await tester.pumpAndSettle();
      expect(find.text('希望锁定前可以再确认一次'), findsOneWidget);
    });

    testWidgets('展开带回复的记录后显示开发者回复并清掉未读', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = MemoryFeedbackStore();
      await store.save([
        FeedbackRecord(
          id: 456,
          receipt: newFeedbackReceipt(),
          type: FeedbackType.bug,
          content: '遇到一个问题',
          contact: '',
          images: 0,
          createdAt: 1700000000000,
          status: FeedbackStatus.resolved,
          reply: '已经修好，请更新到新版本',
          replyUpdatedAt: 5000,
          replyReadAt: 0,
        ),
      ]);
      final api = FakeFeedbackApi()
        ..updates = const [
          FeedbackStatusUpdate(
            id: 456,
            status: FeedbackStatus.resolved,
            reply: '已经修好，请更新到新版本',
            replyUpdatedAt: 5000,
          ),
        ];
      final controller = FeedbackController(LockerApi(), client: api, store: store);
      await controller.load();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: controller,
          child: const MaterialApp(home: Scaffold(body: FeedbackSheet(initialHistory: true))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('开发者有新回复'), findsOneWidget);
      expect(find.text('已经修好，请更新到新版本'), findsNothing);

      await tester.tap(find.text('#456'));
      await tester.pumpAndSettle();
      expect(find.text('已经修好，请更新到新版本'), findsOneWidget);
      expect(find.text('开发者已回复'), findsOneWidget);
      expect(controller.hasUnreadReply, isFalse);
    });

    testWidgets('主页顶部在有未读回复时显示铃铛，点开进入反馈记录', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      messenger.setMockMethodCallHandler(
        const MethodChannel('app_locker/locks'),
        (call) async => <Object>[],
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('app_locker/apps'),
        (call) async => <Object>[],
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('app_locker/events'),
        (call) async => null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('app_locker/permissions'),
        (call) async => {
          'accessibility': true,
          'guardRunning': true,
          'batteryExempt': true,
          'notificationsEnabled': true,
          'deviceAdmin': false,
          'deviceOwner': false,
        },
      );
      final store = MemoryFeedbackStore();
      await store.save([
        FeedbackRecord(
          id: 789,
          receipt: newFeedbackReceipt(),
          type: FeedbackType.other,
          content: '反馈内容',
          contact: '',
          images: 0,
          createdAt: 1700000000000,
          status: FeedbackStatus.processing,
          reply: '正在看',
          replyUpdatedAt: 9000,
          replyReadAt: 0,
        ),
      ]);
      final api = FakeFeedbackApi()
        ..updates = const [
          FeedbackStatusUpdate(
            id: 789,
            status: FeedbackStatus.processing,
            reply: '正在看',
            replyUpdatedAt: 9000,
          ),
        ];
      final feedback = FeedbackController(LockerApi(), client: api, store: store);
      await feedback.load();
      final locker = LockerApi();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AppsController(locker)..reload()),
            ChangeNotifierProvider(create: (_) => LockController(locker)..reload()),
            ChangeNotifierProvider(create: (_) => PermissionController(locker)..refresh()),
            ChangeNotifierProvider.value(value: feedback),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('反馈有新回复'), findsOneWidget);

      await tester.tap(find.byTooltip('反馈有新回复'));
      await tester.pumpAndSettle();
      expect(find.text('反馈记录'), findsOneWidget);
      expect(find.text('#789'), findsOneWidget);
      await tester.tap(find.text('#789'));
      await tester.pumpAndSettle();
      expect(find.text('反馈内容'), findsOneWidget);
      expect(find.text('正在看'), findsOneWidget);
    });
  });
}
