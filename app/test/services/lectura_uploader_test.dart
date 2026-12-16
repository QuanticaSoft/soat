import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:soat/services/lectura_service.dart';
import 'package:soat/services/lectura_uploader.dart';
import 'package:soat/services/pending_lectura_store.dart';

const _mlkit = MlkitReading(
  plate: '1234ABC',
  rawText: '1234 ABC',
  corrections: 0,
  elapsedMs: 300,
);
final _photo = Uint8List.fromList([1, 2, 3]);
final _crop = Uint8List.fromList([4, 5]);

const _offline = RegistroError(ServerFailure('sin red'));
const _rejected = RegistroError(ServerFailure('inválida', retryable: false));

/// Responde con lo que se le encole, en orden; sin respuestas, "sin red".
class _FakeService implements LecturaService {
  final List<FutureOr<RegistroResult>> registros = [];
  final List<ServerFailure?> confirmaciones = [];
  final List<MlkitReading> registered = [];
  final List<(int, String)> confirmed = [];
  int _nextId = 100;

  RegistroOk ok() => RegistroOk(
    id: _nextId++,
    llmPlate: '1234ABC',
    llmElapsedMs: 10,
    llmError: null,
  );

  @override
  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  }) async {
    final result = registros.isEmpty ? _offline : await registros.removeAt(0);
    if (result is RegistroOk) registered.add(mlkit);
    return result;
  }

  @override
  Future<ServerFailure?> confirmar({
    required int id,
    required String finalPlate,
  }) async {
    final failure = confirmaciones.isEmpty ? null : confirmaciones.removeAt(0);
    if (failure == null) confirmed.add((id, finalPlate));
    return failure;
  }
}

void main() {
  late Directory tmp;
  late PendingLecturaStore store;
  late _FakeService service;
  late LecturaUploader uploader;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('soat_cola_');
    store = PendingLecturaStore(Directory('${tmp.path}/cola'));
    service = _FakeService();
    uploader = LecturaUploader(service: service, store: store);
  });

  tearDown(() => tmp.delete(recursive: true));

  Future<RegistroResult> registrar() =>
      uploader.registrar(photo: _photo, crop: _crop, mlkit: _mlkit);

  group('PendingLecturaStore', () {
    test('guarda fotos y metadatos, y los lee de vuelta', () async {
      final pending = await store.add(
        photo: _photo,
        crop: _crop,
        mlkit: _mlkit,
      );

      final listed = await store.list();
      expect(listed.single.key, pending.key);
      expect(listed.single.mlkit?.toJson(), _mlkit.toJson());
      expect(await store.photo(listed.single), _photo);
      expect(await store.crop(listed.single), _crop);
    });

    test('ignora carpetas sin meta.json (escritura interrumpida)', () async {
      await Directory('${store.directory.path}/123').create(recursive: true);
      expect(await store.list(), isEmpty);
    });

    test('lista de la más antigua a la más reciente', () async {
      final first = await store.add(photo: _photo, crop: _crop, mlkit: _mlkit);
      final second = await store.addConfirmacion(
        serverId: 5,
        finalPlate: '1234ABC',
      );

      expect((await store.list()).map((p) => p.key), [first.key, second.key]);
    });
  });

  group('registrar', () {
    test('si sube, no deja nada en la cola', () async {
      service.registros.add(service.ok());

      expect(await registrar(), isA<RegistroOk>());
      expect(await store.list(), isEmpty);
      expect(uploader.pendingCount.value, 0);
    });

    test('sin conexión, la guarda en el teléfono', () async {
      final result = await registrar();

      expect(result, isA<RegistroEnCola>());
      expect((result as RegistroEnCola).reason, 'sin red');
      expect(uploader.pendingCount.value, 1);
    });

    test('si el servidor la rechaza, no la encola', () async {
      service.registros.add(_rejected);

      expect(await registrar(), isA<RegistroError>());
      expect(uploader.pendingCount.value, 0);
    });

    test('al volver la conexión, reenvía la cola', () async {
      await registrar();
      service.registros.addAll([service.ok(), service.ok()]);

      await registrar();
      await uploader.syncPending();

      expect(service.registered, hasLength(2));
      expect(uploader.pendingCount.value, 0);
    });
  });

  group('confirmar', () {
    test('una lectura subida se confirma en el servidor', () async {
      service.registros.add(service.ok());
      final registro = await registrar();

      final result = await uploader.confirmar(registro, '1234ABC');

      expect(result, isA<ConfirmacionEnviada>());
      expect(service.confirmed, [(100, '1234ABC')]);
    });

    test('si la confirmación no sale, se encola sola', () async {
      service.registros.add(service.ok());
      final registro = await registrar();
      service.confirmaciones.add(const ServerFailure('sin red'));

      expect(
        await uploader.confirmar(registro, '1234ABC'),
        isA<ConfirmacionEnCola>(),
      );

      final report = await uploader.syncPending();
      expect(report.sent, 1);
      expect(service.registered, hasLength(1), reason: 'no se resube la foto');
      expect(service.confirmed, [(100, '1234ABC')]);
    });

    test('una lectura en cola guarda la placa y la envía después', () async {
      final registro = await registrar();

      expect(
        await uploader.confirmar(registro, '1234ABC'),
        isA<ConfirmacionEnCola>(),
      );

      service.registros.add(service.ok());
      final report = await uploader.syncPending();
      expect(report.sent, 1);
      expect(service.confirmed, [(100, '1234ABC')]);
      expect(await store.list(), isEmpty);
    });

    test('confirmar mientras la sincronización la sube', () async {
      final registro = await registrar() as RegistroEnCola;
      final upload = Completer<RegistroResult>();
      service.registros.add(upload.future);

      final sync = uploader.syncPending();
      await Future<void>.delayed(Duration.zero);
      final confirmacion = uploader.confirmar(registro, '1234ABC');
      upload.complete(service.ok());

      await sync;
      await confirmacion;
      await uploader.syncPending();
      expect(service.confirmed, [(100, '1234ABC')]);
      expect(await store.list(), isEmpty);
    });
  });

  group('syncPending', () {
    test('se corta en la primera falla de red y conserva la cola', () async {
      await registrar();
      await registrar();

      final report = await uploader.syncPending();

      expect(report.sent, 0);
      expect(report.stoppedBy, 'sin red');
      expect(report.pending, 2);
    });

    test('descarta lo que el servidor rechaza y sigue', () async {
      await registrar();
      await registrar();
      service.registros.addAll([_rejected, service.ok()]);

      final report = await uploader.syncPending();

      expect(report.discarded, 1);
      expect(report.sent, 1);
      expect(report.pending, 0);
    });

    test('dos llamadas simultáneas comparten el mismo envío', () async {
      await registrar();
      service.registros.add(service.ok());

      await Future.wait([uploader.syncPending(), uploader.syncPending()]);

      expect(service.registered, hasLength(1));
    });
  });
}
