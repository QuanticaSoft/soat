import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../recognition/plate_recognizer.dart';
import '../result/plate_result_screen.dart';
import '../services/lectura_uploader.dart';
import 'plate_guide.dart';

class PlateScannerScreen extends StatefulWidget {
  const PlateScannerScreen({super.key, required this.uploader});

  final LecturaUploader uploader;

  @override
  State<PlateScannerScreen> createState() => _PlateScannerScreenState();
}

class _PlateScannerScreenState extends State<PlateScannerScreen>
    with WidgetsBindingObserver {
  final PlateRecognizer _recognizer = PlateRecognizer();
  CameraController? _controller;
  String? _cameraError;
  bool _isProcessing = false;
  // The permission prompt triggers inactive/resumed while initializing;
  // without this guard a second camera would be opened.
  bool _isInitializing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _recognizer.close();
    super.dispose();
  }

  // The camera plugin requires releasing the camera when the app goes to
  // background and recreating it on resume.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive) {
      if (controller == null || !controller.value.isInitialized) return;
      setState(() => _controller = null);
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      // Al volver a la app suele haber señal de nuevo.
      unawaited(widget.uploader.syncPending());
      if (controller == null) _initializeCamera();
    }
  }

  Future<void> _initializeCamera() async {
    if (_isInitializing) return;
    _isInitializing = true;
    try {
      final cameras = await availableCameras();
      final backCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        backCamera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await controller.setFlashMode(FlashMode.off);

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraError = null;
      });
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = _describeCameraError(e));
    } on StateError {
      if (mounted) {
        setState(() => _cameraError = 'No se encontró ninguna cámara.');
      }
    } finally {
      _isInitializing = false;
    }
  }

  String _describeCameraError(CameraException e) {
    switch (e.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
      case 'CameraAccessRestricted':
        return 'La app necesita permiso de cámara. Actívalo en Ajustes.';
      default:
        return 'No se pudo abrir la cámara (${e.code}).';
    }
  }

  Future<void> _captureAndRecognize(Size previewSize) async {
    final controller = _controller;
    if (controller == null ||
        _isProcessing ||
        controller.value.isTakingPicture) {
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final photo = await controller.takePicture();
      final result = await _recognizer.recognize(
        photo.path,
        guide: PlateGuide.cropFractions(previewSize),
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PlateResultScreen(result: result, uploader: widget.uploader),
        ),
      );
    } on Exception catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo leer la placa: $e')));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('SOAT · Leer placa'),
        actions: [_PendingBadge(uploader: widget.uploader)],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final error = _cameraError;
    if (error != null) {
      return _CameraMessage(message: error, onRetry: _initializeCamera);
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }

    // The camera reports a landscape aspect ratio; the app is portrait-only.
    final portraitAspectRatio = 1 / controller.value.aspectRatio;

    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: portraitAspectRatio,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final previewSize = constraints.biggest;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      CameraPreview(controller),
                      const PlateGuideOverlay(),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: _CaptureButton(
                            isProcessing: _isProcessing,
                            onPressed: () => _captureAndRecognize(previewSize),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Encuadra la placa dentro del recuadro y toma la foto',
            style: TextStyle(color: Colors.white),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// Cuántas lecturas esperan conexión; tocarlo las reenvía.
class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.uploader});

  final LecturaUploader uploader;

  Future<void> _sync(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final report = await uploader.syncPending();
    final parts = [
      'Enviadas: ${report.sent}',
      if (report.discarded > 0) 'rechazadas: ${report.discarded}',
      'pendientes: ${report.pending}',
    ];
    final stoppedBy = report.stoppedBy;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          stoppedBy == null
              ? parts.join(' · ')
              : '${parts.join(' · ')}\nSin conexión: $stoppedBy',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([uploader.pendingCount, uploader.isSyncing]),
      builder: (context, _) {
        final count = uploader.pendingCount.value;
        if (count == 0) return const SizedBox.shrink();
        final syncing = uploader.isSyncing.value;
        return TextButton.icon(
          onPressed: syncing ? null : () => _sync(context),
          icon: syncing
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_upload_outlined),
          label: Text('$count pendiente${count == 1 ? '' : 's'}'),
        );
      },
    );
  }
}

class _CaptureButton extends StatelessWidget {
  const _CaptureButton({required this.isProcessing, required this.onPressed});

  final bool isProcessing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 72,
      child: FloatingActionButton(
        onPressed: isProcessing ? null : onPressed,
        shape: const CircleBorder(),
        child: isProcessing
            ? const CircularProgressIndicator()
            : const Icon(Icons.camera_alt, size: 32),
      ),
    );
  }
}

class _CameraMessage extends StatelessWidget {
  const _CameraMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
