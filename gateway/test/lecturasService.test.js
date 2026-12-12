import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createLecturasService } from '../src/lecturasService.js';

// Pool falso que registra las consultas y responde según el SQL.
function fakePool() {
  const queries = [];
  const query = async (sql, params) => {
    queries.push({ sql: sql.replace(/\s+/g, ' ').trim(), params });
    if (sql.includes('INSERT INTO lecturas')) return { rows: [{ id: 7 }] };
    if (sql.includes('UPDATE lecturas SET final_plate')) return { rowCount: params[0] === 7 ? 1 : 0 };
    return { rows: [], rowCount: 1 };
  };
  return { queries, query, connect: async () => ({ query, release: () => {} }) };
}

const lectura = {
  photo: Buffer.from('foto'),
  crop: Buffer.from('recorte'),
  mlkit: { plate: '1234ABC', rawText: 'BOLIVIA\n1234 ABC', corrections: 0, elapsedMs: 320 },
  appVersion: '1.0.0',
};

const geminiOk = (plate) => ({
  models: { generateContent: async () => ({ text: JSON.stringify({ plate }) }) },
});

test('registrar guarda la lectura y las imágenes en una transacción y luego la lectura de Gemini', async () => {
  const pool = fakePool();
  let t = 1000;
  const service = createLecturasService({ pool, ai: geminiOk('1234ABC'), models: ['m1'], now: () => (t += 500) });

  const result = await service.registrar(lectura);

  assert.deepEqual(result, {
    status: 'ok',
    id: 7,
    llm: { plate: '1234ABC', model: 'm1', elapsedMs: 500, error: null },
  });
  const sqls = pool.queries.map((q) => q.sql.split(' ').slice(0, 3).join(' '));
  assert.deepEqual(sqls, ['BEGIN', 'INSERT INTO lecturas', 'INSERT INTO lectura_imagenes', 'COMMIT', 'UPDATE lecturas SET']);
  assert.deepEqual(pool.queries.at(-1).params, [7, '1234ABC', 'm1', 500, null]);
});

test('registrar conserva la lectura de ML Kit aunque Gemini falle', async () => {
  const pool = fakePool();
  const ai = { models: { generateContent: async () => { throw Object.assign(new Error('bad'), { status: 400 }); } } };
  const service = createLecturasService({ pool, ai, models: ['m1'] });

  const result = await service.registrar(lectura);

  assert.equal(result.status, 'ok');
  assert.equal(result.llm.plate, null);
  assert.equal(result.llm.error, '400');
  assert.ok(pool.queries.some((q) => q.sql.startsWith('COMMIT')));
});

test('registrar marca la IA como deshabilitada si no hay API key', async () => {
  const service = createLecturasService({ pool: fakePool(), ai: null, models: [] });
  const result = await service.registrar(lectura);
  assert.deepEqual(result.llm, { plate: null, model: null, elapsedMs: null, error: 'disabled' });
});

test('registrar deshace la transacción si falla al guardar las imágenes', async () => {
  const pool = fakePool();
  const baseQuery = pool.query;
  const query = async (sql, params) => {
    if (sql.includes('lectura_imagenes')) throw new Error('disco lleno');
    return baseQuery(sql, params);
  };
  pool.connect = async () => ({ query, release: () => {} });
  const service = createLecturasService({ pool, ai: null, models: [] });

  await assert.rejects(service.registrar(lectura), /disco lleno/);
  assert.ok(pool.queries.some((q) => q.sql === 'ROLLBACK'));
});

test('confirmar devuelve notFound si la lectura no existe', async () => {
  const service = createLecturasService({ pool: fakePool(), ai: null, models: [] });
  assert.deepEqual(await service.confirmar(7, '1234ABC'), { status: 'ok' });
  assert.deepEqual(await service.confirmar(99, '1234ABC'), { status: 'notFound' });
});
