import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'scanner/plate_scanner_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The plate guide crop assumes a portrait preview.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const SoatApp());
}

class SoatApp extends StatelessWidget {
  const SoatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SOAT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const PlateScannerScreen(),
    );
  }
}
