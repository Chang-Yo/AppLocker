import 'package:flutter/material.dart';

/// Material 3 主题：一个种子色展开整套配色，浅色/深色跟随系统。
ThemeData buildAppTheme(Brightness brightness) {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF4F46E5),
      brightness: brightness,
    ),
    visualDensity: VisualDensity.standard,
  );
}
