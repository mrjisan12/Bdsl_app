import 'package:flutter/material.dart';

import '../features/conversation/conversation_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_shell.dart';
import '../features/settings/settings_screen.dart';
import '../features/sign_to_text/sign_to_text_screen.dart';
import '../features/speech_to_sign/speech_to_sign_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/text_to_sign/text_to_sign_screen.dart';
import '../shared/widgets/app_background.dart';

class AppRoutes {
  static const splash = '/';
  static const home = '/home';
  static const signToText = '/sign-to-text';
  static const speechToSign = '/speech-to-sign';
  static const textToSign = '/text-to-sign';
  static const conversation = '/conversation';
  static const history = '/history';
  static const settings = '/settings';

  static Route<dynamic> onGenerateRoute(RouteSettings routeSettings) {
    final args = routeSettings.arguments;
    final routes = <String, WidgetBuilder>{
      splash: (_) => const SplashScreen(),
      home: (_) => const HomeShell(),
      signToText: (_) => SignToTextScreen(
        returnPrediction: args is bool ? args : false,
      ),
      speechToSign: (_) => SpeechToSignScreen(
        initialWord: args is String ? args : null,
      ),
      textToSign: (_) => TextToSignScreen(
        initialText: args is String ? args : null,
      ),
      conversation: (_) => const _StandalonePage(
        title: 'Conversation',
        child: ConversationScreen(),
      ),
      history: (_) => const HistoryScreen(),
      settings: (_) => const _StandalonePage(
        title: 'Settings',
        child: SettingsScreen(showTitle: false),
      ),
    };

    return PageRouteBuilder(
      settings: routeSettings,
      pageBuilder: (context, animation, secondaryAnimation) {
        return routes[routeSettings.name]?.call(context) ?? const HomeShell();
      },
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: .98, end: 1).animate(curved),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 300),
    );
  }
}

class _StandalonePage extends StatelessWidget {
  const _StandalonePage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(title)),
      body: AppBackground(child: SafeArea(top: false, child: child)),
    );
  }
}
