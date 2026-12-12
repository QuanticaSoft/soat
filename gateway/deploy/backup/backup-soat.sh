#!/usr/bin/env bash
# Respaldo diario de la base soat (solo esa: las demás bases de la Pi no son de SOAT)
# al disco USB. Lo corre soat-backup.timer.
set -euo pipefail

BACKUP_MOUNT="${BACKUP_MOUNT:-/mnt/data}"
BACKUP_DIR="${BACKUP_DIR:-$BACKUP_MOUNT/backups/soat}"
KEEP_DAYS="${KEEP_DAYS:-30}"
ENV_FILE="${ENV_FILE:-$HOME/soat-gateway/.env}"

# El disco se desmonta solo si la Pi se queda sin tensión (pasó el 2026-09-23):
# sin este chequeo el respaldo caería en /mnt/data de la microSD, que es justo
# lo que no queremos.
if ! mountpoint -q "$BACKUP_MOUNT"; then
  echo "ERROR: $BACKUP_MOUNT no está montado; no se hace el respaldo." >&2
  exit 1
fi

# Solo las variables PG*: el .env también tiene la key de Gemini y otros secretos.
while IFS='=' read -r key value; do
  export "$key=$value"
done < <(grep -E '^PG(HOST|PORT|DATABASE|USER|PASSWORD)=' "$ENV_FILE")

mkdir -p "$BACKUP_DIR"
target="$BACKUP_DIR/soat-$(date +%Y-%m-%d_%H%M).dump"

# Formato custom de pg_dump: ya va comprimido y se restaura con pg_restore.
# Se escribe a .tmp y se renombra, así un corte a mitad nunca deja un .dump roto.
pg_dump --format=custom --no-owner --file="$target.tmp" "$PGDATABASE"
mv "$target.tmp" "$target"
echo "Respaldo OK: $target ($(du -h "$target" | cut -f1))"

find "$BACKUP_DIR" -name 'soat-*.dump' -mtime +"$KEEP_DAYS" -print -delete
find "$BACKUP_DIR" -name 'soat-*.dump.tmp' -mmin +60 -delete
