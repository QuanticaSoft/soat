import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../plates/bolivian_plate_parser.dart';
import '../recognition/plate_recognizer.dart';
import '../services/lectura_service.dart';
import '../services/lectura_uploader.dart';

class PlateResultScreen extends StatefulWidget {
  const PlateResultScreen({
    super.key,
    required this.result,
    required this.uploader,
    this.parser = const BolivianPlateParser(),
  });

  final PlateRecognitionResult result;
  final LecturaUploader uploader;
  final BolivianPlateParser parser;

  @override
  State<PlateResultScreen> createState() => _PlateResultScreenState();
}

class _PlateResultScreenState extends State<PlateResultScreen> {
  late final TextEditingController _plateController = TextEditingController(
    text: widget.result.match?.plate ?? '',
  );
  RegistroResult? _registro;
  bool _userEdited = false;
  bool _isConfirming = false;

  @override
  void initState() {
    super.initState();
    _registrar();
  }

  @override
  void dispose() {
    _plateController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    final result = widget.result;
    RegistroResult registro;
    try {
      registro = await widget.uploader.registrar(
        photo: await result.uploadPhoto,
        crop: result.croppedImage,
        mlkit: MlkitReading(
          plate: result.match?.plate,
          rawText: result.rawText,
          corrections: result.match?.corrections ?? 0,
          elapsedMs: result.elapsed.inMilliseconds,
        ),
      );
    } catch (e) {
      registro = RegistroError(
        ServerFailure('No se pudo preparar la foto: $e', retryable: false),
      );
    }
    if (!mounted) return;

    setState(() {
      _registro = registro;
      // Gemini es más confiable que una lectura de ML Kit corregida o vacía,
      // pero nunca se pisa lo que el usuario ya escribió.
      final llmPlate = registro is RegistroOk ? registro.llmPlate : null;
      final mlkitIsExact = widget.result.match?.isExact ?? false;
      if (llmPlate != null && !mlkitIsExact && !_userEdited) {
        _plateController.text = llmPlate;
      }
    });
  }

  Future<void> _confirmar(RegistroResult registro) async {
    setState(() => _isConfirming = true);
    final result = await widget.uploader.confirmar(
      registro,
      widget.parser.normalize(_plateController.text),
    );
    if (!mounted) return;

    setState(() => _isConfirming = false);
    final message = switch (result) {
      ConfirmacionEnviada() => 'Placa confirmada y guardada.',
      ConfirmacionEnCola() =>
        'Sin conexión: la placa quedó en el teléfono y se enviará después.',
      ConfirmacionFallida(:final message) => message,
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    if (result is! ConfirmacionFallida) Navigator.of(context).pop();
  }

  void _usePlate(String plate) {
    setState(() {
      _plateController.text = plate;
      _userEdited = true;
    });
  }

  bool get _isValid => widget.parser.isValid(_plateController.text);

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final registro = _registro;
    final theme = Theme.of(context);
    final mlkitPlate = result.match?.plate;
    final llmPlate = registro is RegistroOk ? registro.llmPlate : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Placa detectada')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(result.croppedImage, fit: BoxFit.contain),
          ),
          const SizedBox(height: 24),
          _MlkitStatus(
            match: result.match,
            elapsedMs: result.elapsed.inMilliseconds,
          ),
          const SizedBox(height: 8),
          _LlmStatus(registro: registro),
          if (mlkitPlate != null && llmPlate != null && mlkitPlate != llmPlate)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text('ML Kit: $mlkitPlate'),
                    onPressed: () => _usePlate(mlkitPlate),
                  ),
                  ActionChip(
                    label: Text('IA: $llmPlate'),
                    onPressed: () => _usePlate(llmPlate),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _plateController,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 4,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(7),
              _UpperCaseFormatter(),
            ],
            decoration: InputDecoration(
              labelText: 'Placa real (corrígela si hace falta)',
              border: const OutlineInputBorder(),
              errorText: _plateController.text.isEmpty || _isValid
                  ? null
                  : 'Formato esperado: 1234ABC',
            ),
            onChanged: (_) => setState(() => _userEdited = true),
          ),
          const SizedBox(height: 24),
          if (registro is RegistroOk || registro is RegistroEnCola)
            FilledButton.icon(
              onPressed: _isValid && !_isConfirming
                  ? () => _confirmar(registro!)
                  : null,
              icon: _isConfirming
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: const Text('Confirmar placa'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.camera_alt),
            label: const Text('Escanear otra placa'),
          ),
          const SizedBox(height: 16),
          ExpansionTile(
            title: const Text('Texto detectado por el OCR'),
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: SelectableText(
                  result.rawText.isEmpty ? '(sin texto)' : result.rawText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MlkitStatus extends StatelessWidget {
  const _MlkitStatus({required this.match, required this.elapsedMs});

  final PlateMatch? match;
  final int elapsedMs;

  @override
  Widget build(BuildContext context) {
    final (icon, color, message) = switch (match) {
      null => (Icons.error_outline, Colors.red, 'no detectó la placa'),
      PlateMatch(isExact: true, :final plate) => (
        Icons.check_circle,
        Colors.green,
        plate,
      ),
      PlateMatch(:final plate, :final corrections) => (
        Icons.warning_amber,
        Colors.orange,
        '$plate ($corrections carácter(es) corregidos)',
      ),
    };
    return _StatusRow(
      icon: Icon(icon, color: color),
      text: 'ML Kit: $message · $elapsedMs ms',
    );
  }
}

class _LlmStatus extends StatelessWidget {
  const _LlmStatus({required this.registro});

  final RegistroResult? registro;

  @override
  Widget build(BuildContext context) {
    return switch (registro) {
      null => const _StatusRow(
        icon: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        text: 'IA (Gemini): leyendo y guardando…',
      ),
      RegistroOk(llmPlate: final plate?, :final llmElapsedMs) => _StatusRow(
        icon: const Icon(Icons.auto_awesome, color: Colors.indigo),
        text: 'IA (Gemini): $plate · ${llmElapsedMs ?? '?'} ms',
      ),
      RegistroOk(llmError: final error?) => _StatusRow(
        icon: const Icon(Icons.cloud_off, color: Colors.grey),
        text: 'IA (Gemini) no disponible ($error). Lectura guardada.',
      ),
      RegistroOk() => const _StatusRow(
        icon: Icon(Icons.help_outline, color: Colors.orange),
        text: 'IA (Gemini): no pudo leer la placa. Lectura guardada.',
      ),
      RegistroEnCola(:final reason) => _StatusRow(
        icon: const Icon(Icons.cloud_upload_outlined, color: Colors.orange),
        text:
            'Sin conexión: la lectura quedó guardada en el teléfono y se '
            'enviará después. Confírmala igual. ($reason)',
      ),
      RegistroError(:final message) => _StatusRow(
        icon: const Icon(Icons.cloud_off, color: Colors.red),
        text: 'No se guardó la lectura: $message',
      ),
    };
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.icon, required this.text});

  final Widget icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        icon,
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
