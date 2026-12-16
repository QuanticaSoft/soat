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

  factory MlkitReading.fromJson(Map<String, dynamic> json) => MlkitReading(
    plate: json['plate'] as String?,
    rawText: json['rawText'] as String,
    corrections: json['corrections'] as int,
    elapsedMs: json['elapsedMs'] as int,
  );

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
  const RegistroError(this.failure);

  final ServerFailure failure;

  String get message => failure.message;
}

/// No se pudo subir: quedó guardada en el teléfono y se reenviará cuando
/// haya conexión.
class RegistroEnCola extends RegistroResult {
  const RegistroEnCola({required this.pendingKey, required this.reason});

  final String pendingKey;
  final String reason;
}

class ServerFailure {
  const ServerFailure(this.message, {this.retryable = true});

  final String message;

  /// false cuando el servidor rechazó los datos (400/404/413): reenviarlos
  /// daría el mismo error. Un token inválido (401) sí se reintenta, porque se
  /// arregla en el servidor sin perder la lectura.
  final bool retryable;
}

/// Sube cada lectura al backend, que la guarda y la vuelve a leer con
/// Gemini. La app nunca habla con Gemini: la API key vive en el servidor.
abstract class LecturaService {
  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  });

  /// Devuelve null si se guardó.
  Future<ServerFailure?> confirmar({
    required int id,
    required String finalPlate,
  });
}

class HttpLecturaService implements LecturaService {
  HttpLecturaService({
    required this.baseUrl,
    required this.appToken,
    required this.appVersion,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Sin slash final, p. ej. `https://<dominio>/soat`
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
      final (status, body) = await _post('lecturas.php', {
        'photoBase64': base64Encode(photo),
        'cropBase64': base64Encode(crop),
        'mimeType': 'image/jpeg',
        'mlkit': mlkit.toJson(),
        'appVersion': appVersion,
      }, timeout: const Duration(seconds: 75));

      if (body['status'] != 'ok') return RegistroError(_failure(status, body));
      final llm = body['llm'] as Map<String, dynamic>? ?? const {};
      return RegistroOk(
        id: body['id'] as int,
        llmPlate: llm['plate'] as String?,
        llmElapsedMs: llm['elapsedMs'] as int?,
        llmError: llm['error'] as String?,
      );
    } catch (e) {
      return RegistroError(_unreachable(e));
    }
  }

  @override
  Future<ServerFailure?> confirmar({
    required int id,
    required String finalPlate,
  }) async {
    try {
      final (status, body) = await _post('confirmar.php', {
        'id': id,
        'finalPlate': finalPlate,
      }, timeout: const Duration(seconds: 15));
      return body['status'] == 'ok' ? null : _failure(status, body);
    } catch (e) {
      return _unreachable(e);
    }
  }

  // El token va en el body porque Apache descarta el header Authorization
  // bajo PHP-FPM en el hosting.
  Future<(int, Map<String, dynamic>)> _post(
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
    if (res.statusCode == 413) return (413, const <String, dynamic>{});
    final body = jsonDecode(res.body);
    if (body is! Map<String, dynamic>) {
      throw FormatException(
        'Respuesta inválida del servidor (${res.statusCode}).',
      );
    }
    return (res.statusCode, body);
  }

  static const _rejectedStatuses = {400, 404, 413};

  ServerFailure _failure(int status, Map<String, dynamic> body) =>
      ServerFailure(
        (body['message'] as String?) ?? 'Error del servidor ($status).',
        retryable: !_rejectedStatuses.contains(status),
      );

  ServerFailure _unreachable(Object error) =>
      ServerFailure('No se pudo contactar al servidor: $error');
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
  Future<ServerFailure?> confirmar({
    required int id,
    required String finalPlate,
  }) async => null;
}
