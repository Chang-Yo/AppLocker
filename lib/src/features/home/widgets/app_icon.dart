import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../state/apps_controller.dart';

/// 应用图标：从原生侧异步取 PNG 字节，取不到时显示首字符占位方块。
class AppIcon extends StatelessWidget {
  const AppIcon({
    super.key,
    required this.packageName,
    required this.label,
    this.size = 44,
  });

  final String packageName;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: context.read<AppsController>().iconFor(packageName),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        final radius = BorderRadius.circular(size * 0.22);
        if (bytes == null) {
          return Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: radius,
            ),
            child: Text(
              label.isEmpty ? '?' : label.substring(0, 1),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          );
        }
        // 图标字节是异步来的：淡入一次；列表滚动时同一图标不重复动画。
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 200),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: ClipRRect(
            borderRadius: radius,
            child: Image.memory(
              bytes,
              width: size,
              height: size,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      },
    );
  }
}
