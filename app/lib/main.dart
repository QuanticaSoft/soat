import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config/app_config.dart';
import 'scanner/plate_scanner_screen.dart';
import 'services/lectura_service.dart';
import 'services/lectura_uploader.dart';
import 'services/pending_lectura_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The plate guide crop assumes a portrait preview.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final uploader = LecturaUploader(
    service: _createLecturaService(),
    store: await PendingLecturaStore.open(),
  );
  await uploader.refreshPendingCount();
  runApp(SoatApp(uploader: uploader));
  unawaited(uploader.syncPending());
}

LecturaService _createLecturaService() {
  if (AppConfig.useMock) return MockLecturaService();
  return HttpLecturaService(
    baseUrl: AppConfig.apiUrl,
    appToken: AppConfig.appToken,
    appVersion: AppConfig.appVersion,
  );
}

class SoatApp extends StatelessWidget {
  const SoatApp({super.key, required this.uploader});

  final LecturaUploader uploader;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SOAT',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: PlateScannerScreen(uploader: uploader),
    );
  }
}
