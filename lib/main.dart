import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/config/api_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.load();
  runApp(const BdslConnectApp());
}
