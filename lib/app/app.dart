import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/services/app_settings.dart';
import 'routes.dart';
import 'theme.dart';

class BdslConnectApp extends StatelessWidget {
  const BdslConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final platformBrightness =
            WidgetsBinding.instance.platformDispatcher.platformBrightness;
        final isDark = switch (settings.themeMode) {
          ThemeMode.dark => true,
          ThemeMode.light => false,
          ThemeMode.system => platformBrightness == Brightness.dark,
        };
        final overlayStyle = (isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent);

        SystemChrome.setSystemUIOverlayStyle(overlayStyle);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: MaterialApp(
            title: 'BdSL Connect',
            debugShowCheckedModeBanner: false,
            theme: BdslTheme.light(),
            darkTheme: BdslTheme.dark(),
            themeMode: settings.themeMode,
            themeAnimationDuration: Duration.zero,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final scale = settings.largeText ? 1.15 : 1.0;
              return MediaQuery(
                data: media.copyWith(textScaler: TextScaler.linear(scale)),
                child: child ?? const SizedBox.shrink(),
              );
            },
            onGenerateRoute: AppRoutes.onGenerateRoute,
            initialRoute: AppRoutes.splash,
          ),
        );
      },
    );
  }
}
