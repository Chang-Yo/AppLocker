import 'dart:convert';

/// 发布服务器上的版本信息文件（latest.json）解析出来的内容。
///
/// 官网 Worker 同步 Release 时生成，例如：
///
/// ```json
/// { "version": "1.0.1", "notes": "修复了……", "sha256": "c2a7…" }
/// ```
///
/// 安装包的地址不写在文件里，而是按约定的命名规则由版本号推出来
/// （和 latest.json 同一个目录下的 applocker-v<版本>.apk），这样文件名和地址永远对得上。
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.apkUri,
    this.sha256,
  });

  /// 最新版本号，如 "1.0.1"。
  final String version;

  /// 这次更新改了什么；可以不写。
  final String notes;

  /// 安装包的下载地址。
  final Uri apkUri;

  /// 安装包的 SHA-256（小写十六进制），下载完先校验再交给系统安装器。
  /// 早期版本的 latest.json 没有这个字段；没有时跳过校验。
  final String? sha256;

  /// 解析 latest.json 的内容。[manifestUrl] 是 latest.json 自己的地址。
  /// 内容不对时抛出 [FormatException]，消息可以直接展示给用户。
  factory UpdateInfo.parse(String source, {required Uri manifestUrl}) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const FormatException('版本信息不是合法的 JSON');
    }
    if (json is! Map) throw const FormatException('版本信息的格式不对');
    final version = normalizeVersion(json['version']?.toString() ?? '');
    final rawSha256 = json['sha256']?.toString().trim().toLowerCase() ?? '';
    return UpdateInfo(
      version: version,
      notes: json['notes']?.toString().trim() ?? '',
      apkUri: manifestUrl.resolve('applocker-v$version.apk'),
      // 只认长得像哈希的值：服务器写了别的东西时跳过校验，不让更新卡死。
      sha256: RegExp(r'^[0-9a-f]{64}$').hasMatch(rawSha256) ? rawSha256 : null,
    );
  }
}

/// 把版本号整理成 "1.0.1" 这种标准写法（去掉首尾空白和开头的 v）。
/// 格式不对时抛出 [FormatException]。
String normalizeVersion(String version) {
  final cleaned = version.trim().replaceFirst(RegExp(r'^[vV]'), '');
  if (!RegExp(r'^\d+(\.\d+)*$').hasMatch(cleaned)) {
    throw FormatException('版本号格式不对：$version');
  }
  return cleaned;
}

/// [candidate] 比 [current] 新时为 true。逐段按数字比较（1.10.0 比 1.9.0 新），缺的段当 0。
bool isNewerVersion(String candidate, String current) {
  final a = normalizeVersion(candidate).split('.').map(int.parse).toList();
  final b = normalizeVersion(current).split('.').map(int.parse).toList();
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}
