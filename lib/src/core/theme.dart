import 'package:flutter/material.dart';

/// Material 3 主题。
///
/// 取色遵循 Material You：Android 13+ 会传入系统从壁纸生成的 [dynamicScheme]，
/// 应用强调色跟着用户壁纸走（Google 自家应用的行为）；拿不到时退回品牌色。
/// 组件层再做三处统一：页面切换用预测性返回手势、提示条浮起圆角、
/// 底部弹层自带拖拽把手——这些都是 Google 应用的默认观感。
ThemeData buildAppTheme(Brightness brightness, ColorScheme? dynamicScheme) {
  final scheme = dynamicScheme ??
      ColorScheme.fromSeed(
        seedColor: _brandSeed,
        brightness: brightness,
      );
  return ThemeData(
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Android 14+ 返回手势会实时预览上一页（需在 Manifest 里声明
        // enableOnBackInvokedCallback）；系统不支持时自动退回普通转场。
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      },
    ),
    snackBarTheme: const SnackBarThemeData(
      // 浮起的圆角提示条，不贴着屏幕底边；Google 应用（Drive、设置）都是这种。
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: true,
    ),
    // 列表的 leading/trailing 图标统一用灰调（Google 设置的做法），
    // 强调色留给状态和按钮；分隔线统一走 outlineVariant。
    listTileTheme: ListTileThemeData(iconColor: scheme.onSurfaceVariant),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
  );
}

/// 品牌种子色（靛蓝）：只在拿不到壁纸取色时兜底，比如测试环境。
const Color _brandSeed = Color(0xFF4F46E5);
