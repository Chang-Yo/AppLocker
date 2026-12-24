import 'package:app_locker/src/features/about/update_notes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('更新说明按 Markdown 渲染标题、列表、加粗、代码和链接', (tester) async {
    const notes = '''
## What's Changed
* feat: 修复 **重要** 问题 by @Chang-Yo in https://github.com/Chang-Yo/AppLocker/pull/1
* feat: 兼容 [Android 13](https://example.com) 和 `minSdk`

**Full Changelog**: https://github.com/Chang-Yo/AppLocker/commits/v1.0.1
''';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: UpdateNotes(notes)),
        ),
      ),
    );

    expect(find.text("What's Changed"), findsOneWidget);
    expect(find.textContaining('修复'), findsOneWidget);
    expect(find.textContaining('重要'), findsOneWidget);
    expect(find.textContaining('Android 13'), findsOneWidget);
    expect(find.textContaining('Full Changelog'), findsOneWidget);
    // 原始 Markdown 标记不应该原样显示给用户。
    expect(find.textContaining('##'), findsNothing);
    expect(find.textContaining('**'), findsNothing);
    expect(find.textContaining('[Android 13]'), findsNothing);
  });

  testWidgets('没有更新说明时不占空间', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: UpdateNotes('   ')),
      ),
    );
    expect(find.byType(Container), findsNothing);
  });
}
