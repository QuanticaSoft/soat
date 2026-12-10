# SOAT

Aplicación móvil que lee la placa de un vehículo con la cámara del teléfono y muestra su número.

## Flujo

1. Tomar una foto de la placa con la cámara.
2. Reconocer los caracteres alfanuméricos (OCR).
3. Mostrar el número de placa.

## Stack previsto

- App: Flutter + Google ML Kit Text Recognition (on-device), con fallback a un LLM con visión.
- Backend: PHP + PostgreSQL.

## Ramas

- `main`: producción.
- `dev`: desarrollo. Las features van en `feature/*` → PR a `dev` → PR `dev` → `main`.

Ver el estudio de alternativas en [docs/estudio-alternativas.md](docs/estudio-alternativas.md).
