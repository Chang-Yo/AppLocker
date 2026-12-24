import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/permission_controller.dart';
import '../../state/terms_controller.dart';

/// 条款确认页：用户必须勾选“我已知晓风险，愿意继续使用”才能进入应用。
///
/// 只确认一次；条款内容有实质变化时，原生侧的版本号会升高，这页会重新出现。
/// 没有任何跳过的入口——按返回键就是退出应用。
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  bool _agreed = false;

  Future<void> _accept() async {
    final controller = context.read<TermsController>();
    final ok = await controller.accept();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('确认没有保存成功，请再试一次。')),
      );
      return;
    }
    // 确认的同时守护服务已经启动，重新读一次状态，主页才不会提示“守护服务没有在运行”。
    await context.read<PermissionController>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final terms = context.watch<TermsController>();
    final ready = _agreed && !terms.accepting;

    return Scaffold(
      appBar: AppBar(title: const Text('使用前请先确认')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Text(
                    'AppLocker 比普通应用“更深”：它常驻后台，盯着屏幕上的窗口，'
                    '在锁定时段内真的不让你用被锁的应用。'
                    '下面是它会做的事、可能出的问题和恢复办法，请读完再确认。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const _Section(
                    title: 'AppLocker 会在后台做什么',
                    bullets: [
                      '无障碍服务：认出屏幕上的窗口属于哪个应用，并在被锁应用上面盖一层界面。技术上具备读取界面内容的能力，代码只用它取“窗口属于哪个应用”和窗口位置，不读取文字和控件。',
                      '守护服务：通知栏常驻一条“AppLocker 守护中”，让系统不把它当后台应用清理。通知消失，说明守护已停。',
                      '电池优化白名单：设为“不受限制”，否则部分系统的一键清理会把它一起杀掉。',
                      '开机自启：重启手机后自动恢复守护。',
                      '设备管理器（可选）：激活后，系统设置里的“强行停止”不再起作用，卸载前要求先停用。挡不住电脑上的 adb。AppLocker 不锁屏、不清除数据。',
                      '深度模式（可选，需用电脑执行一条命令开启）：锁定由系统直接执行——锁定时段内被锁应用被暂停，点图标提示“被工作政策阻止”，重启后照样生效。',
                      '深度模式开启期间，状态栏会显示“受管理”图标，快捷设置底部显示“此设备属于您的组织”。AppLocker 只用“暂停应用”这一项能力，不锁屏、不清除数据、不读取位置。',
                      '匿名使用统计（默认开启，可在“关于”页底部关闭）：每天最多发送两次匿名计数，只包含北京时间的日期、当天随机生成的编号、是否仍安装并运行、当天是否使用过锁定功能（设置锁定、有锁定生效或拦截/暂停被锁应用）。不包含锁定记录、应用列表或设备标识；服务端只保存编号的哈希，180 天后删除。',
                    ],
                  ),
                  const _Section(
                    title: '可能出的问题',
                    bullets: [
                      '锁定一经确认就不能解除、不能修改：只能等它到期，或者卸载 AppLocker。“每日重复”的锁定不会到期。',
                      '锁定期间，被锁应用从任何入口（图标、通知、小部件、多任务、分屏）都打不开。系统应用也能锁——请不要锁定紧急情况下要用的应用。',
                      '守护可能被停止：关闭无障碍服务、强行停止（设备管理器激活后点不动）、厂商清理工具，都会让锁定失效。不能保证在所有设备上一直有效。',
                      '深度模式下 AppLocker 打不开时，被暂停的应用会一直暂停，只能用电脑执行一条 adb 命令退出（命令在“加固”页和项目主页的说明里）。手边没有电脑时只能等。拿不准就别开深度模式。',
                      '数据与网络：锁定规则只保存在本机，不上传。联网只用于这些事：打开应用及从后台回到前台时自动（以及主动点“检查更新”时）向 applocker.changyo.me 读取版本信息，有新版本且你确认后才下载安装包并交给系统安装器；提交反馈时发送反馈内容、选填的联系方式和截图，以及 AppLocker 版本、Android 版本（截图保留 60 天）；查看回复时用本机保存的随机回执查询处理状态；开启匿名统计时每天发送上述匿名计数。卸载或清除 AppLocker 的数据会清除规则；系统自动备份开着时，重装后可能被恢复。',
                    ],
                  ),
                  const _Section(
                    title: '出问题时怎么恢复',
                    bullets: [
                      '关闭无障碍服务（系统设置 → 无障碍）：所有拦截立刻停止。',
                      '彻底移除：卸载 AppLocker。激活过设备管理器的话，系统会要求先停用；深度模式打不开时，先用电脑执行退出命令再卸载。',
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '本软件按“原样”提供，不附带任何形式的担保。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: _agreed,
                    onChanged: terms.accepting
                        ? null
                        : (value) => setState(() => _agreed = value ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      '我已知晓上述风险，愿意继续使用',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: ready ? _accept : null,
                  child: Text(terms.accepting ? '正在保存…' : '确认并继续'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 一个小节：标题 + 若干条要点。
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.bullets});

  final String title;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final text in bullets) _Bullet(text),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Icon(
              Icons.circle,
              size: 6,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
