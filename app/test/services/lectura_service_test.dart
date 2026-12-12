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
    void Function(http.Request)? onRequest,
  }) {
    return HttpLecturaService(
      baseUrl: 'https://example.test/soat',
      appToken: 'token-app',
      appVersion: '1.1.0',
      client: MockClient((request) async {
        onRequest?.call(request);
        return http.Response(jsonEncode(response), 200);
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

    test('devuelve el error del servidor', () async {
      final service = serviceReturning({
        'status': 'invalid',
        'message': 'Token de la app inválido.',
      });

      final result = await service.registrar(
        photo: photo,
        crop: crop,
        mlkit: mlkit,
      );

      expect(result, isA<RegistroError>());
      expect((result as RegistroError).message, 'Token de la app inválido.');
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

    test('devuelve el mensaje si el servidor rechaza', () async {
      final service = serviceReturning({
        'status': 'notFound',
        'message': 'No existe.',
      });

      expect(
        await service.confirmar(id: 9, finalPlate: '1234ABC'),
        'No existe.',
      );
    });
  });
}
