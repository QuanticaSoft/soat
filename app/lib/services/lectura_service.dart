import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Lo que ML Kit leyó en el teléfono, tal como se registra en el servidor.
class MlkitReading {
  const MlkitReading({
    required this.plate,
    required this.rawText,
    required this.corrections,
    required this.elapsedMs,
  });

  final String? plate;
  final String rawText;
  final int corrections;
  final int elapsedMs;

  Map<String, Object?> toJson() => {
    'plate': plate,
    'rawText': rawText,
    'corrections': corrections,
    'elapsedMs': elapsedMs,
  };
}

sealed class RegistroResult {
  const RegistroResult();
}

/// La lectura quedó guardada. [llmPlate] es null si Gemini no leyó la placa
/// o falló ([llmError] lo explica).
class RegistroOk extends RegistroResult {
  const RegistroOk({
    required this.id,
    required this.llmPlate,
    required this.llmElapsedMs,
    required this.llmError,
  });

  final int id;
  final String? llmPlate;
  final int? llmElapsedMs;
  final String? llmError;
}

class RegistroError extends RegistroResult {
  const RegistroError(this.message);

  final String message;
}

/// Sube cada lectura al backend, que la guarda y la vuelve a leer con
/// Gemini. La app nunca habla con Gemini: la API key vive en el servidor.
abstract class LecturaService {
  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  });

  /// Devuelve null si se guardó, o el mensaje de error.
  Future<String?> confirmar({required int id, required String finalPlate});
}

class HttpLecturaService implements LecturaService {
  HttpLecturaService({
    required this.baseUrl,
    required this.appToken,
    required this.appVersion,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Sin slash final, p. ej. https://<dominio>/soat
  final String baseUrl;
  final String appToken;
  final String appVersion;
  final http.Client _client;

  @override
  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  }) async {
    try {
      // Más que el timeout del PHP hacia el gateway (60 s, que incluye los
      // reintentos de Gemini).
      final body = await _post('lecturas.php', {
        'photoBase64': base64Encode(photo),
        'cropBase64': base64Encode(crop),
        'mimeType': 'image/jpeg',
        'mlkit': mlkit.toJson(),
        'appVersion': appVersion,
      }, timeout: const Duration(seconds: 75));

      if (body['status'] != 'ok') return RegistroError(_message(body));
      final llm = body['llm'] as Map<String, dynamic>? ?? const {};
      return RegistroOk(
        id: body['id'] as int,
        llmPlate: llm['plate'] as String?,
        llmElapsedMs: llm['elapsedMs'] as int?,
        llmError: llm['error'] as String?,
      );
    } catch (e) {
      return RegistroError('No se pudo contactar al servidor: $e');
    }
  }

  @override
  Future<String?> confirmar({
    required int id,
    required String finalPlate,
  }) async {
    try {
      final body = await _post('confirmar.php', {
        'id': id,
        'finalPlate': finalPlate,
      }, timeout: const Duration(seconds: 15));
      return body['status'] == 'ok' ? null : _message(body);
    } catch (e) {
      return 'No se pudo contactar al servidor: $e';
    }
  }

  // El token va en el body porque Apache descarta el header Authorization
  // bajo PHP-FPM en el hosting.
  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, Object?> payload, {
    required Duration timeout,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/$endpoint'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'token': appToken, ...payload}),
        )
        .timeout(timeout);
    final body = jsonDecode(res.body);
    if (body is! Map<String, dynamic>) {
      throw const FormatException('Respuesta inválida del servidor.');
    }
    return body;
  }

  String _message(Map<String, dynamic> body) =>
      (body['message'] as String?) ?? 'Error del servidor.';
}

/// Para correr la app sin backend (sin --dart-define=SOAT_API_URL).
class MockLecturaService implements LecturaService {
  MockLecturaService({this.delay = const Duration(milliseconds: 800)});

  final Duration delay;
  int _nextId = 1;

  @override
  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  }) async {
    await Future<void>.delayed(delay);
    return RegistroOk(
      id: _nextId++,
      llmPlate: mlkit.plate,
      llmElapsedMs: delay.inMilliseconds,
      llmError: null,
    );
  }

  @override
  Future<String?> confirmar({
    required int id,
    required String finalPlate,
  }) async => null;
}
