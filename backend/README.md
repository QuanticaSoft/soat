# SOAT — API en el hosting (`https://<dominio>/soat`)

Proxy público entre la app y `soat-gateway` (Raspberry Pi). Valida el token de la app, aplica un
rate-limit propio (SQLite) y reenvía al gateway, que el túnel `soat-tunnel` publica en
`127.0.0.1:4200` de este servidor. No comparte código, base ni configuración con otras apps del
hosting.

## Endpoints

- `POST /soat/lecturas.php` — `{token, photoBase64, cropBase64, mimeType:"image/jpeg", mlkit:{...}, appVersion}`
  → `{status:"ok", id, llm:{plate, model, elapsedMs, error}}`. Espera hasta 60 s al gateway (Gemini).
- `POST /soat/confirmar.php` — `{token, id, finalPlate}` → `{status:"ok"}`.
- `GET /soat/revisar.php` — página de revisión (login con contraseña): fotos, recortes, lectura de
  ML Kit, de Gemini y placa confirmada, con % de aciertos de cada motor.

El token de la app va en el body JSON: bajo PHP-FPM, Apache no reenvía el header `Authorization`.
Por lo mismo `revisar.php` usa formulario + sesión en vez de HTTP Basic.

## Despliegue

`HOSTING` es el alias SSH del hosting y `DOCROOT` la carpeta pública del dominio
(no se versionan datos de la infraestructura):

```bash
rsync -avz --delete \
  --exclude='config.local.php' --exclude='data/*.sqlite' --exclude='README.md' \
  backend/ "$HOSTING:$DOCROOT/soat/"
```

Primera vez, en el hosting:

```bash
mkdir -p ~/soat-data
cp $DOCROOT/soat/config.local.php.example $DOCROOT/soat/config.local.php
php $DOCROOT/soat/bin/set-review-password.php   # pide la contraseña de revisar.php sin mostrarla
```

Completar `config.local.php` con `gateway_api_key` (igual al `.env` de la Pi), `app_token` (igual
al `--dart-define=SOAT_APP_TOKEN` de la app, generado con `openssl rand -base64 32`) y
`review_password_hash` (lo completa el comando anterior).

Si PHP-FPM no puede escribir el SQLite en `~/soat-data`, aplicar el contexto
SELinux de escritura para httpd: `chcon -t httpd_sys_rw_content_t ~/soat-data`.

## Verificación

```bash
curl -s https://<dominio>/soat/confirmar.php -d '{}'     # → 401 invalid
curl -s https://<dominio>/soat/config.local.php          # → 403
```
