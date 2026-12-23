/// 设备上可启动应用的一条记录（由原生 PackageManager 提供）。
class DeviceApp {
  const DeviceApp({
    required this.packageName,
    required this.label,
    required this.isSystem,
  });

  final String packageName;
  final String label;
  final bool isSystem;

  static DeviceApp fromMap(Map<Object?, Object?> map) => DeviceApp(
        packageName: map['packageName']! as String,
        label: map['label']! as String,
        isSystem: map['isSystem'] == true,
      );
}
