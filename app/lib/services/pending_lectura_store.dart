import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'lectura_service.dart';

/// Una lectura que todavía no terminó de llegar al servidor.
///
/// Si [serverId] es null falta subirla completa (fotos + ML Kit); si no, ya
/// está registrada y solo falta enviar [finalPlate].
class PendingLectura {
  const PendingLectura({
    required this.key,
    required this.capturedAt,
    this.mlkit,
    this.serverId,
    this.finalPlate,
  });

  factory PendingLectura.fromJson(String key, Map<String, dynamic> json) {
    final mlkit = json['mlkit'] as Map<String, dynamic>?;
    return PendingLectura(
      key: key,
      capturedAt: DateTime.parse(json['capturedAt'] as String),
      mlkit: mlkit == null ? null : MlkitReading.fromJson(mlkit),
      serverId: json['serverId'] as int?,
      finalPlate: json['finalPlate'] as String?,
    );
  }

  final String key;
  final DateTime capturedAt;
  final MlkitReading? mlkit;
  final int? serverId;
  final String? finalPlate;

  PendingLectura copyWith({int? serverId, String? finalPlate}) =>
      PendingLectura(
        key: key,
        capturedAt: capturedAt,
        mlkit: mlkit,
        serverId: serverId ?? this.serverId,
        finalPlate: finalPlate ?? this.finalPlate,
      );

  Map<String, Object?> toJson() => {
    'capturedAt': capturedAt.toIso8601String(),
    'mlkit': mlkit?.toJson(),
    'serverId': serverId,
    'finalPlate': finalPlate,
  };
}

/// Lecturas pendientes guardadas en disco: cada una es una carpeta con
/// foto.jpg, recorte.jpg y meta.json.
///
/// meta.json se escribe al final y por renombre atómico, así una carpeta sin
/// él es una escritura interrumpida y se ignora.
class PendingLecturaStore {
  PendingLecturaStore(this.directory);

  final Directory directory;

  // Application Support y no cache/temp: Android vacía esos cuando le falta
  // espacio y se perderían lecturas.
  static Future<PendingLecturaStore> open() async {
    final base = await getApplicationSupportDirectory();
    return PendingLecturaStore(Directory('${base.path}/lecturas_pendientes'));
  }

  Future<PendingLectura> add({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  }) async {
    final pending = PendingLectura(
      key: _newKey(),
      capturedAt: DateTime.now(),
      mlkit: mlkit,
    );
    final dir = await Directory(_pathOf(pending.key)).create(recursive: true);
    await File('${dir.path}/foto.jpg').writeAsBytes(photo, flush: true);
    await File('${dir.path}/recorte.jpg').writeAsBytes(crop, flush: true);
    await save(pending);
    return pending;
  }

  /// La lectura ya está en el servidor; solo falta su placa final.
  Future<PendingLectura> addConfirmacion({
    required int serverId,
    required String finalPlate,
  }) async {
    final pending = PendingLectura(
      key: _newKey(),
      capturedAt: DateTime.now(),
      serverId: serverId,
      finalPlate: finalPlate,
    );
    await Directory(_pathOf(pending.key)).create(recursive: true);
    await save(pending);
    return pending;
  }

  Future<void> save(PendingLectura pending) async {
    final tmp = File('${_pathOf(pending.key)}/meta.json.tmp');
    await tmp.writeAsString(jsonEncode(pending.toJson()), flush: true);
    await tmp.rename('${_pathOf(pending.key)}/meta.json');
  }

  Future<PendingLectura?> get(String key) async {
    final meta = File('${_pathOf(key)}/meta.json');
    if (!await meta.exists()) return null;
    try {
      final json = jsonDecode(await meta.readAsString());
      return PendingLectura.fromJson(key, json as Map<String, dynamic>);
    } on FormatException {
      return null;
    }
  }

  /// De la más antigua a la más reciente.
  Future<List<PendingLectura>> list() async {
    if (!await directory.exists()) return const [];
    final result = <PendingLectura>[];
    await for (final entity in directory.list()) {
      if (entity is! Directory) continue;
      final pending = await get(
        entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      );
      if (pending != null) result.add(pending);
    }
    result.sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    return result;
  }

  Future<Uint8List> photo(PendingLectura pending) =>
      File('${_pathOf(pending.key)}/foto.jpg').readAsBytes();

  Future<Uint8List> crop(PendingLectura pending) =>
      File('${_pathOf(pending.key)}/recorte.jpg').readAsBytes();

  Future<void> remove(String key) async {
    final dir = Directory(_pathOf(key));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  String _pathOf(String key) => '${directory.path}/$key';

  String _newKey() => DateTime.now().microsecondsSinceEpoch.toString();
}
