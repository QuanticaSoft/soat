import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../plates/bolivian_plate_parser.dart';
import '../recognition/plate_recognizer.dart';

class PlateResultScreen extends StatefulWidget {
  const PlateResultScreen({
    super.key,
    required this.result,
    this.parser = const BolivianPlateParser(),
  });

  final PlateRecognitionResult result;
  final BolivianPlateParser parser;

  @override
  State<PlateResultScreen> createState() => _PlateResultScreenState();
}

class _PlateResultScreenState extends State<PlateResultScreen> {
  late final TextEditingController _plateController = TextEditingController(
    text: widget.result.match?.plate ?? '',
  );

  @override
  void dispose() {
    _plateController.dispose();
    super.dispose();
  }

  bool get _isValid => widget.parser.isValid(_plateController.text);

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final theme = Theme.of(context);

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
          _ReadingStatus(match: result.match),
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
              labelText: 'Número de placa',
              border: const OutlineInputBorder(),
              errorText: _plateController.text.isEmpty || _isValid
                  ? null
                  : 'Formato esperado: 1234ABC',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            'Leído en ${result.elapsed.inMilliseconds} ms',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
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

class _ReadingStatus extends StatelessWidget {
  const _ReadingStatus({required this.match});

  final PlateMatch? match;

  @override
  Widget build(BuildContext context) {
    final (icon, color, message) = switch (match) {
      null => (
        Icons.error_outline,
        Colors.red,
        'No se detectó la placa. Escríbela manualmente o vuelve a intentar.',
      ),
      PlateMatch(isExact: true) => (
        Icons.check_circle,
        Colors.green,
        'Placa leída correctamente.',
      ),
      PlateMatch(:final corrections) => (
        Icons.warning_amber,
        Colors.orange,
        'Se corrigieron $corrections carácter(es). Verifica la placa.',
      ),
    };

    return Row(
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(message)),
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
