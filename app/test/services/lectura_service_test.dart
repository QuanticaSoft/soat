import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soat/services/lectura_service.dart';

void main() {
  const mlkit = MlkitReading(
    plate: '1234ABC',
    rawText: 'BOLIVIA\n1234 ABC',
    corrections: 0,
    elapsedMs: 320,
  );
  final photo = Uint8List.fromList([1, 2, 3]);
  final crop = Uint8List.fromList([4, 5]);

  HttpLecturaService serviceReturning(
    Map<String, Object?> response, {
    int statusCode = 200,
    void Function(http.Request)? onRequest,
  }) {
    return HttpLecturaService(
      baseUrl: 'https://example.test/soat',
      appToken: 'token-app',
      appVersion: '1.1.0',
      client: MockClient((request) async {
        onRequest?.call(request);
        return http.Response(jsonEncode(response), statusCode);
      }),
    );
  }

  group('registrar', () {
    test('envía token, imágenes en base64 y la lectura de ML Kit', () async {
      late http.Request sent;
      final service = serviceReturning({
        'status': 'ok',
        'id': 7,
        'llm': {'plate': '1234ABC', 'elapsedMs': 2100, 'error': null},
      }, onRequest: (r) => sent = r);

      await service.registrar(photo: photo, crop: crop, mlkit: mlkit);

      expect(sent.url.toString(), 'https://example.test/soat/lecturas.php');
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      expect(body['token'], 'token-app');
      expect(body['photoBase64'], base64Encode(photo));
      expect(body['cropBase64'], base64Encode(crop));
      expect(body['mimeType'], 'image/jpeg');
      expect(body['appVersion'], '1.1.0');
      expect(body['mlkit'], mlkit.toJson());
    });

    test('devuelve la lectura de Gemini', () async {
      final service = serviceReturning({
        'status': 'ok',
        'id': 7,
        'llm': {'plate': '1234ABC', 'elapsedMs': 2100, 'error': null},
      });

      final result = await service.registrar(
        photo: photo,
        crop: crop,
        mlkit: mlkit,
      );

      expect(result, isA<RegistroOk>());
      final ok = result as RegistroOk;
      expect(ok.id, 7);
      expect(ok.llmPlate, '1234ABC');
      expect(ok.llmElapsedMs, 2100);
      expect(ok.llmError, isNull);
    });

    Future<ServerFailure> failureFor(int statusCode) async {
      final service = serviceReturning({
        'status': 'invalid',
        'message': 'Rechazada.',
      }, statusCode: statusCode);
      final result = await service.registrar(
        photo: photo,
        crop: crop,
        mlkit: mlkit,
      );
      return (result as RegistroError).failure;
    }

    test('un 400 no se reintenta: los datos no van a cambiar', () async {
      final failure = await failureFor(400);
      expect(failure.message, 'Rechazada.');
      expect(failure.retryable, isFalse);
    });

    test('un token inválido (401) se reintenta', () async {
      expect((await failureFor(401)).retryable, isTrue);
    });

    test('un gateway caído (502) se reintenta', () async {
      expect((await failureFor(502)).retryable, isTrue);
    });

    test('una respuesta HTML del hosting se reintenta', () async {
      final service = HttpLecturaService(
        baseUrl: 'https://example.test/soat',
        appToken: 't',
        appVersion: '1',
        client: MockClient((_) async => http.Response('<html>', 503)),
      );

      final result = await service.registrar(
        photo: photo,
        crop: crop,
        mlkit: mlkit,
      );

      expect((result as RegistroError).failure.retryable, isTrue);
    });

    test('convierte fallas de red en error', () async {
      final service = HttpLecturaService(
        baseUrl: 'https://example.test/soat',
        appToken: 't',
        appVersion: '1',
        client: MockClient((_) async => throw http.ClientException('sin red')),
      );

      final result = await service.registrar(
        photo: photo,
        crop: crop,
        mlkit: mlkit,
      );

      expect(result, isA<RegistroError>());
      expect((result as RegistroError).failure.retryable, isTrue);
    });
  });

  group('confirmar', () {
    test('envía la placa final y devuelve null si se guardó', () async {
      late http.Request sent;
      final service = serviceReturning({
        'status': 'ok',
      }, onRequest: (r) => sent = r);

      final error = await service.confirmar(id: 7, finalPlate: '1234ABC');

      expect(error, isNull);
      expect(sent.url.path, '/soat/confirmar.php');
      expect(jsonDecode(sent.body), {
        'token': 'token-app',
        'id': 7,
        'finalPlate': '1234ABC',
      });
    });

    test('una lectura inexistente (404) no se reintenta', () async {
      final service = serviceReturning({
        'status': 'notFound',
        'message': 'No existe.',
      }, statusCode: 404);

      final failure = await service.confirmar(id: 9, finalPlate: '1234ABC');

      expect(failure?.message, 'No existe.');
      expect(failure?.retryable, isFalse);
    });
  });
}
