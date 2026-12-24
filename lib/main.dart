import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'src/app.dart';
import 'src/data/platform/locker_api.dart';
import 'src/state/apps_controller.dart';
import 'src/state/feedback_controller.dart';
import 'src/state/lock_controller.dart';
import 'src/state/permission_controller.dart';
import 'src/state/terms_controller.dart';
import 'src/state/update_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final api = LockerApi();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => TermsController(api)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) => PermissionController(api)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) => LockController(api)..reload(),
        ),
        ChangeNotifierProvider(
          create: (_) => AppsController(api)..reload(),
        ),
        ChangeNotifierProvider(
          create: (_) => UpdateController(api)..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => FeedbackController(api)..load()..refreshStatus(),
        ),
      ],
      child: const AppLockerApp(),
    ),
  );
}
