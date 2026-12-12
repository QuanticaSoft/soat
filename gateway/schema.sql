-- Base "soat" en el Postgres de la Raspberry Pi (ver README para crearla).
-- Ejecutar como el rol soat_gateway:  psql -h 127.0.0.1 -U soat_gateway -d soat -f schema.sql

-- Una fila por foto tomada en la app: lo que leyó ML Kit en el teléfono,
-- lo que leyó Gemini en el servidor y la placa que confirmó el usuario.
CREATE TABLE IF NOT EXISTS lecturas (
  id                SERIAL PRIMARY KEY,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  app_version       TEXT NOT NULL,
  mlkit_plate       TEXT,
  mlkit_raw_text    TEXT NOT NULL,
  mlkit_corrections SMALLINT NOT NULL,
  mlkit_ms          INTEGER NOT NULL,
  llm_plate         TEXT,
  llm_model         TEXT,
  llm_ms            INTEGER,
  llm_error         TEXT,
  final_plate       TEXT,
  confirmed_at      TIMESTAMPTZ,
  photo_sha256      CHAR(64) NOT NULL
);

-- Las fotos se guardan (a diferencia de celulares-platform) porque en esta
-- fase hay que revisarlas para medir y ajustar los motores de lectura.
-- En BYTEA quedan incluidas en el pg_dump del respaldo.
CREATE TABLE IF NOT EXISTS lectura_imagenes (
  lectura_id INTEGER NOT NULL REFERENCES lecturas (id) ON DELETE CASCADE,
  tipo       TEXT NOT NULL CHECK (tipo IN ('foto', 'recorte')),
  mime       TEXT NOT NULL,
  data       BYTEA NOT NULL,
  PRIMARY KEY (lectura_id, tipo)
);
