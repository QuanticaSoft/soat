import { normalizePlate } from './plates.js';

const PROMPT = `La imagen es una foto tomada con un celular a un vehículo en Bolivia.
Devuelve el número de la placa del vehículo: 3 o 4 dígitos seguidos de 3 letras (ej. 1234ABC).
Ignora el texto "BOLIVIA", nombres de concesionarias, stickers y cualquier otro texto.
No inventes ni completes caracteres: si la placa no se ve o no se lee entera, devuelve plate vacío.`;

const RESPONSE_SCHEMA = {
  type: 'object',
  properties: {
    plate: { type: 'string', description: 'Placa sin espacios ni guiones, o vacío si no se lee.' },
  },
  required: ['plate'],
};

// `ai` se inyecta (un GoogleGenAI real o un fake en los tests).
export async function extractPlate(ai, model, imageBuffer, mimeType) {
  const response = await ai.models.generateContent({
    model,
    contents: [
      { inlineData: { data: imageBuffer.toString('base64'), mimeType } },
      PROMPT,
    ],
    config: {
      responseMimeType: 'application/json',
      responseJsonSchema: RESPONSE_SCHEMA,
    },
  });

  let parsed;
  try {
    parsed = JSON.parse(response.text ?? '');
  } catch {
    throw new Error(`Respuesta de Gemini no es JSON: ${String(response.text).slice(0, 200)}`);
  }
  return normalizePlate(parsed?.plate);
}

// En el nivel gratuito la saturación (503) y la cuota (429) son por modelo,
// así que se pasa en seguida al siguiente en vez de esperar en el mismo
// (aprendido en celulares-platform). La segunda vuelta no empieza pasado
// `maxElapsedMs` para no exceder el timeout de 60 s del PHP del hosting.
const TRY_NEXT_MODEL_STATUSES = [429, 503];

export async function extractPlateWithFallback(ai, models, imageBuffer, mimeType, options = {}) {
  const {
    rounds = 2,
    pauseBetweenRoundsMs = 3000,
    maxElapsedMs = 40000,
    sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
    now = Date.now,
  } = options;
  const startedAt = now();

  let lastError;
  for (let round = 0; round < rounds; round++) {
    if (round > 0) {
      if (now() - startedAt > maxElapsedMs) break;
      await sleep(pauseBetweenRoundsMs);
    }
    for (const model of models) {
      try {
        const plate = await extractPlate(ai, model, imageBuffer, mimeType);
        return { plate, model };
      } catch (err) {
        if (!TRY_NEXT_MODEL_STATUSES.includes(err.status)) throw err;
        lastError = err;
      }
    }
  }
  throw lastError;
}
