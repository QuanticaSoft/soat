import { createHash } from 'node:crypto';
import { extractPlateWithFallback } from './plateExtractor.js';

// `pool` y `ai` se inyectan para poder probar el servicio sin Postgres ni
// Gemini reales. `ai` es null cuando no hay GEMINI_API_KEY.
export function createLecturasService({ pool, ai, models, now = Date.now }) {
  async function registrar({ photo, crop, mlkit, appVersion }) {
    const id = await insertarLectura({ photo, crop, mlkit, appVersion });

    // Se guarda antes de llamar a Gemini: si la IA falla o tarda, la lectura
    // de ML Kit y sus fotos no se pierden.
    const llm = await leerConGemini(photo);
    await pool.query(
      `UPDATE lecturas SET llm_plate = $2, llm_model = $3, llm_ms = $4, llm_error = $5 WHERE id = $1`,
      [id, llm.plate, llm.model, llm.elapsedMs, llm.error],
    );

    return { status: 'ok', id, llm };
  }

  async function insertarLectura({ photo, crop, mlkit, appVersion }) {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query(
        `INSERT INTO lecturas
           (app_version, mlkit_plate, mlkit_raw_text, mlkit_corrections, mlkit_ms, photo_sha256)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id`,
        [
          appVersion,
          mlkit.plate,
          mlkit.rawText,
          mlkit.corrections,
          mlkit.elapsedMs,
          createHash('sha256').update(photo).digest('hex'),
        ],
      );
      const id = rows[0].id;
      await client.query(
        `INSERT INTO lectura_imagenes (lectura_id, tipo, mime, data)
         VALUES ($1, 'foto', 'image/jpeg', $2), ($1, 'recorte', 'image/jpeg', $3)`,
        [id, photo, crop],
      );
      await client.query('COMMIT');
      return id;
    } catch (err) {
      await client.query('ROLLBACK');
      throw err;
    } finally {
      client.release();
    }
  }

  async function leerConGemini(photo) {
    if (!ai) return { plate: null, model: null, elapsedMs: null, error: 'disabled' };

    const startedAt = now();
    try {
      const { plate, model } = await extractPlateWithFallback(ai, models, photo, 'image/jpeg');
      return { plate, model, elapsedMs: now() - startedAt, error: null };
    } catch (err) {
      console.error('Gemini falló:', err);
      return {
        plate: null,
        model: null,
        elapsedMs: now() - startedAt,
        error: String(err.status ?? err.message ?? err).slice(0, 500),
      };
    }
  }

  async function confirmar(id, finalPlate) {
    const { rowCount } = await pool.query(
      `UPDATE lecturas SET final_plate = $2, confirmed_at = now() WHERE id = $1`,
      [id, finalPlate],
    );
    return rowCount === 1 ? { status: 'ok' } : { status: 'notFound' };
  }

  async function listar({ limit, offset }) {
    const [lecturas, resumen] = await Promise.all([
      pool.query(
        `SELECT id, created_at, app_version, mlkit_plate, mlkit_raw_text, mlkit_corrections,
                mlkit_ms, llm_plate, llm_model, llm_ms, llm_error, final_plate, confirmed_at
           FROM lecturas
          ORDER BY id DESC
          LIMIT $1 OFFSET $2`,
        [limit, offset],
      ),
      pool.query(
        `SELECT count(*)::int AS total,
                count(final_plate)::int AS confirmadas,
                count(*) FILTER (WHERE mlkit_plate = final_plate)::int AS mlkit_aciertos,
                count(*) FILTER (WHERE llm_plate = final_plate)::int AS llm_aciertos,
                round(avg(mlkit_ms))::int AS mlkit_ms_promedio,
                round(avg(llm_ms) FILTER (WHERE llm_error IS NULL))::int AS llm_ms_promedio
           FROM lecturas`,
      ),
    ]);
    return { status: 'ok', resumen: resumen.rows[0], lecturas: lecturas.rows };
  }

  async function imagen(id, tipo) {
    const { rows } = await pool.query(
      `SELECT mime, data FROM lectura_imagenes WHERE lectura_id = $1 AND tipo = $2`,
      [id, tipo],
    );
    return rows[0] ?? null;
  }

  return { registrar, confirmar, listar, imagen };
}
