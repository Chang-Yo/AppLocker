import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'src/app.dart';
import 'src/data/platform/locker_api.dart';
import 'src/state/apps_controller.dart';
import 'src/state/lock_controller.dart';
import 'src/state/permission_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final api = LockerApi();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => PermissionController(api)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) => LockController(api)..reload(),
        ),
        ChangeNotifierProvider(
          create: (_) => AppsController(api)..reload(),
        ),
      ],
      child: const AppLockerApp(),
    ),
  );
}
