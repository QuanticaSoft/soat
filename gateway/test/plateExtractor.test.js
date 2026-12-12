import { test } from 'node:test';
import assert from 'node:assert/strict';
import { extractPlate, extractPlateWithFallback } from '../src/plateExtractor.js';
import { normalizePlate } from '../src/plates.js';

function fakeAi(responses) {
  const calls = [];
  return {
    calls,
    models: {
      generateContent: async (params) => {
        calls.push(params);
        const next = responses.shift();
        if (next instanceof Error) throw next;
        return { text: next };
      },
    },
  };
}

function apiError(status) {
  return Object.assign(new Error(`HTTP ${status}`), { status });
}

const noSleep = { sleep: async () => {} };

test('normalizePlate acepta formatos comunes y rechaza lo que no es placa boliviana', () => {
  assert.equal(normalizePlate('1234 abc'), '1234ABC');
  assert.equal(normalizePlate('123-ABC'), '123ABC');
  assert.equal(normalizePlate(''), null);
  assert.equal(normalizePlate('ABC1234'), null);
  assert.equal(normalizePlate('12345ABC'), null);
  assert.equal(normalizePlate(null), null);
});

test('extractPlate manda la foto en línea con esquema JSON y normaliza la placa', async () => {
  const ai = fakeAi([JSON.stringify({ plate: '2468-klm' })]);
  const plate = await extractPlate(ai, 'modelo-x', Buffer.from('jpg'), 'image/jpeg');

  assert.equal(plate, '2468KLM');
  const [params] = ai.calls;
  assert.equal(params.model, 'modelo-x');
  assert.deepEqual(params.contents[0], {
    inlineData: { data: Buffer.from('jpg').toString('base64'), mimeType: 'image/jpeg' },
  });
  assert.equal(params.config.responseMimeType, 'application/json');
  assert.deepEqual(params.config.responseJsonSchema.required, ['plate']);
});

test('extractPlate devuelve null si Gemini no ve la placa o inventa un formato', async () => {
  assert.equal(await extractPlate(fakeAi([JSON.stringify({ plate: '' })]), 'm', Buffer.from('x'), 'image/jpeg'), null);
  assert.equal(await extractPlate(fakeAi([JSON.stringify({ plate: 'BOLIVIA' })]), 'm', Buffer.from('x'), 'image/jpeg'), null);
});

test('extractPlate falla si la respuesta no es JSON', async () => {
  await assert.rejects(
    extractPlate(fakeAi(['no json']), 'm', Buffer.from('x'), 'image/jpeg'),
    /no es JSON/,
  );
});

test('extractPlateWithFallback pasa al siguiente modelo ante 503 o 429', async () => {
  const ai = fakeAi([apiError(503), apiError(429), JSON.stringify({ plate: '1234ABC' })]);
  const result = await extractPlateWithFallback(ai, ['a', 'b', 'c'], Buffer.from('x'), 'image/jpeg', noSleep);

  assert.deepEqual(result, { plate: '1234ABC', model: 'c' });
  assert.deepEqual(ai.calls.map((c) => c.model), ['a', 'b', 'c']);
});

test('extractPlateWithFallback no reintenta errores que no son de saturación o cuota', async () => {
  const ai = fakeAi([apiError(400)]);
  await assert.rejects(extractPlateWithFallback(ai, ['a', 'b'], Buffer.from('x'), 'image/jpeg', noSleep));
  assert.equal(ai.calls.length, 1);
});

test('extractPlateWithFallback hace una segunda vuelta si todos fallan y aún hay tiempo', async () => {
  const ai = fakeAi([apiError(503), apiError(503), JSON.stringify({ plate: '123ABC' })]);
  const result = await extractPlateWithFallback(ai, ['a', 'b'], Buffer.from('x'), 'image/jpeg', noSleep);
  assert.deepEqual(result, { plate: '123ABC', model: 'a' });
});

test('extractPlateWithFallback no empieza otra vuelta pasado el tiempo máximo', async () => {
  let t = 0;
  const ai = fakeAi([apiError(503), apiError(503)]);
  await assert.rejects(
    extractPlateWithFallback(ai, ['a', 'b'], Buffer.from('x'), 'image/jpeg', {
      ...noSleep,
      now: () => (t += 50000),
    }),
  );
  assert.equal(ai.calls.length, 2);
});
