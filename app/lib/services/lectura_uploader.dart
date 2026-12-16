import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'lectura_service.dart';
import 'pending_lectura_store.dart';

sealed class ConfirmacionResult {
  const ConfirmacionResult();
}

class ConfirmacionEnviada extends ConfirmacionResult {
  const ConfirmacionEnviada();
}

/// Sin conexión: la placa quedó guardada y se enviará con la cola.
class ConfirmacionEnCola extends ConfirmacionResult {
  const ConfirmacionEnCola();
}

class ConfirmacionFallida extends ConfirmacionResult {
  const ConfirmacionFallida(this.message);

  final String message;
}

class SyncReport {
  const SyncReport({
    required this.sent,
    required this.discarded,
    required this.pending,
    this.stoppedBy,
  });

  final int sent;

  /// Rechazadas por el servidor (datos inválidos): reenviarlas no sirve.
  final int discarded;
  final int pending;

  /// La falla de red que cortó el envío, si la hubo.
  final String? stoppedBy;
}

/// Sube las lecturas y, si no hay conexión, las deja en el teléfono para
/// reenviarlas después: en la calle la señal falla y antes se perdían.
class LecturaUploader {
  LecturaUploader({required this.service, required this.store});

  final LecturaService service;
  final PendingLecturaStore store;

  final ValueNotifier<int> pendingCount = ValueNotifier(0);
  final ValueNotifier<bool> isSyncing = ValueNotifier(false);

  // Lecturas de la cola que la sincronización ya subió, por si el usuario
  // confirma la placa justo después de que su carpeta se borró.
  final Map<String, int> _uploadedIds = {};

  Future<SyncReport>? _runningSync;
  Future<void> _storeLock = Future.value();

  Future<void> refreshPendingCount() async {
    pendingCount.value = (await store.list()).length;
  }

  Future<RegistroResult> registrar({
    required Uint8List photo,
    required Uint8List crop,
    required MlkitReading mlkit,
  }) async {
    final result = await service.registrar(
      photo: photo,
      crop: crop,
      mlkit: mlkit,
    );
    switch (result) {
      case RegistroOk():
        if (pendingCount.value > 0) unawaited(syncPending());
        return result;
      case RegistroError(:final failure) when failure.retryable:
        try {
          final pending = await _locked(
            () => store.add(photo: photo, crop: crop, mlkit: mlkit),
          );
          await refreshPendingCount();
          return RegistroEnCola(
            pendingKey: pending.key,
            reason: failure.message,
          );
        } on FileSystemException catch (e) {
          return RegistroError(
            ServerFailure(
              '${failure.message}. Tampoco se pudo guardar en el teléfono: '
              '${e.message}',
              retryable: false,
            ),
          );
        }
      case RegistroError() || RegistroEnCola():
        return result;
    }
  }

  Future<ConfirmacionResult> confirmar(
    RegistroResult registro,
    String finalPlate,
  ) async {
    switch (registro) {
      case RegistroOk(:final id):
        return _confirmarEnServidor(id, finalPlate);
      case RegistroEnCola(:final pendingKey):
        final uploadedId = _uploadedIds[pendingKey];
        if (uploadedId != null) {
          return _confirmarEnServidor(uploadedId, finalPlate);
        }
        final queued = await _locked(() async {
          final pending = await store.get(pendingKey);
          if (pending == null) return false;
          await store.save(pending.copyWith(finalPlate: finalPlate));
          return true;
        });
        if (queued) return const ConfirmacionEnCola();
        // La sincronización la subió mientras tanto.
        final id = _uploadedIds[pendingKey];
        return id == null
            ? const ConfirmacionFallida('La lectura ya no está en el teléfono.')
            : _confirmarEnServidor(id, finalPlate);
      case RegistroError(:final message):
        return ConfirmacionFallida(message);
    }
  }

  /// Reenvía la cola en orden. Se corta en la primera falla de red: si no hay
  /// conexión, seguir solo gastaría batería esperando timeouts.
  Future<SyncReport> syncPending() =>
      _runningSync ??= _sync().whenComplete(() => _runningSync = null);

  Future<SyncReport> _sync() async {
    isSyncing.value = true;
    var sent = 0;
    var discarded = 0;
    String? stoppedBy;
    try {
      for (final queued in await store.list()) {
        switch (await _send(queued)) {
          case _Sent():
            sent++;
          case _Discarded():
            discarded++;
          case _Stopped(:final reason):
            stoppedBy = reason;
        }
        if (stoppedBy != null) break;
      }
    } finally {
      await refreshPendingCount();
      isSyncing.value = false;
    }
    return SyncReport(
      sent: sent,
      discarded: discarded,
      pending: pendingCount.value,
      stoppedBy: stoppedBy,
    );
  }

  Future<_SendOutcome> _send(PendingLectura queued) async {
    var pending = queued;
    if (pending.serverId == null) {
      final result = await service.registrar(
        photo: await store.photo(pending),
        crop: await store.crop(pending),
        mlkit: pending.mlkit!,
      );
      switch (result) {
        case RegistroOk(:final id):
          _uploadedIds[pending.key] = id;
          // Se relee: el usuario pudo confirmar la placa durante la subida.
          final latest = await _locked(() async {
            final current = await store.get(pending.key) ?? pending;
            final updated = current.copyWith(serverId: id);
            if (updated.finalPlate == null) {
              await store.remove(pending.key);
            } else {
              await store.save(updated);
            }
            return updated;
          });
          if (latest.finalPlate == null) return const _Sent();
          pending = latest;
        case RegistroError(:final failure) when !failure.retryable:
          await _locked(() => store.remove(pending.key));
          return const _Discarded();
        case RegistroError(:final failure):
          return _Stopped(failure.message);
        case RegistroEnCola():
          return _Stopped('Respuesta inesperada.');
      }
    }

    final failure = await service.confirmar(
      id: pending.serverId!,
      finalPlate: pending.finalPlate!,
    );
    if (failure != null && failure.retryable) return _Stopped(failure.message);
    await _locked(() => store.remove(pending.key));
    return failure == null ? const _Sent() : const _Discarded();
  }

  Future<ConfirmacionResult> _confirmarEnServidor(
    int id,
    String finalPlate,
  ) async {
    final failure = await service.confirmar(id: id, finalPlate: finalPlate);
    if (failure == null) return const ConfirmacionEnviada();
    if (!failure.retryable) return ConfirmacionFallida(failure.message);
    try {
      await _locked(
        () => store.addConfirmacion(serverId: id, finalPlate: finalPlate),
      );
      await refreshPendingCount();
      return const ConfirmacionEnCola();
    } on FileSystemException catch (e) {
      return ConfirmacionFallida('${failure.message} (${e.message})');
    }
  }

  // Serializa los cambios a la cola entre la pantalla y la sincronización.
  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _storeLock.then((_) => action());
    _storeLock = result.then((_) {}, onError: (_) {});
    return result;
  }
}

sealed class _SendOutcome {
  const _SendOutcome();
}

class _Sent extends _SendOutcome {
  const _Sent();
}

class _Discarded extends _SendOutcome {
  const _Discarded();
}

class _Stopped extends _SendOutcome {
  const _Stopped(this.reason);

  final String reason;
}
