import 'package:flutter/material.dart';

import 'routes.dart';
import 'theme.dart';

class BdslConnectApp extends StatelessWidget {
  const BdslConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BdSL Connect',
      debugShowCheckedModeBanner: false,
      theme: BdslTheme.light(),
      darkTheme: BdslTheme.dark(),
      themeMode: ThemeMode.system,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      initialRoute: AppRoutes.splash,
    );
  }
}
