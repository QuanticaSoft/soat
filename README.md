# SOAT

Aplicación móvil que lee la placa de un vehículo con la cámara del teléfono y muestra su número.

## Flujo

1. Tomar una foto de la placa con la cámara.
2. Reconocer los caracteres alfanuméricos (OCR).
3. Mostrar el número de placa.

## Estructura

- `app/` — App Flutter: cámara con recuadro guía, OCR on-device con Google ML Kit y parser de placas bolivianas. Sube cada lectura al backend.
- `backend/` — API PHP en el hosting: valida el token de la app y reenvía al gateway. Incluye `revisar.php` para revisar las lecturas.
- `gateway/` — Servicio Node en una Raspberry Pi: guarda las lecturas en PostgreSQL y las vuelve a leer con Gemini.

Cada carpeta tiene su README con instalación y despliegue.

## Ramas

- `main`: producción.
- `dev`: desarrollo. Las features van en `feature/*` → PR a `dev` → PR `dev` → `main`.

Ver el estudio de alternativas en [docs/estudio-alternativas.md](docs/estudio-alternativas.md).
