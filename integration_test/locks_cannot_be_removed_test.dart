import 'package:app_locker/src/data/lock_rule.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// 端到端测试，要在模拟器或真机上跑：
///
///     flutter test integration_test/locks_cannot_be_removed_test.dart -d <设备>
///
/// 验证的是原生那一侧：已有的规则不能被覆盖、没有删除规则的接口、还有锁定时不让退出深度模式。
/// 界面上本来就走不到这些路径（这正是目的），所以这里直接调通道。
///
/// 原生没有删除接口，所以测试留下的规则清不掉：这里锁的是一个设备上不存在的包名，
/// 两分钟后自动到期，之后被原生顺手清理，不影响任何真实应用。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 每次运行换一个包名：上一次运行留下的规则可能还没到期。
  final probePackage =
      'com.changyo.probe.${DateTime.now().microsecondsSinceEpoch}';
  final api = LockerApi();

  LockRule countdown(int minutes) => LockRule(
        packageName: probePackage,
        mode: LockMode.countdown,
        untilMillis: DateTime.now()
            .add(Duration(minutes: minutes))
            .millisecondsSinceEpoch,
        label: 'probe',
      );

  testWidgets('已有的规则不能被覆盖，也没有删除规则的接口', (tester) async {
    final first = await api.setLock(countdown(2));
    expect(first.packageName, probePackage);
    final originalEnd = first.untilMillis;

    // 同一个应用再锁一次（换个时长）：原生拒绝。
    await expectLater(
      api.setLock(countdown(1)),
      throwsA(isA<PlatformException>()
          .having((error) => error.code, 'code', 'already_locked')),
    );

    // 删除规则的接口已经不存在了。
    await expectLater(
      const MethodChannel('app_locker/locks')
          .invokeMethod<bool>('removeLock', {'packageName': probePackage}),
      throwsA(isA<MissingPluginException>()),
    );

    // 还有没到期的锁定时，原生拒绝退出深度模式。
    await expectLater(
      const MethodChannel('app_locker/permissions')
          .invokeMethod<bool>('leaveDeepMode'),
      throwsA(isA<PlatformException>()
          .having((error) => error.code, 'code', 'locks_active')),
    );

    // 折腾完之后，第一条规则原封不动。
    final rules = await api.getLocks();
    final rule = rules.singleWhere((rule) => rule.packageName == probePackage);
    expect(rule.untilMillis, originalEnd);
  });
}
