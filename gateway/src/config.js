// Los secretos (password de DB, API key compartida con el hosting, key de
// Gemini) llegan por variables de entorno desde un .env no versionado.
export const config = {
  port: Number(process.env.PORT || 4200),
  apiKey: process.env.SOAT_GATEWAY_API_KEY,
  gemini: {
    // Sin key la lectura con IA queda deshabilitada, pero las lecturas de
    // ML Kit se siguen registrando.
    apiKey: process.env.GEMINI_API_KEY || null,
    // En orden de preferencia: un 503 o 429 en uno pasa al siguiente.
    models: (process.env.GEMINI_MODELS || 'gemini-flash-lite-latest,gemini-flash-latest,gemini-3.5-flash')
      .split(',')
      .map((m) => m.trim())
      .filter(Boolean),
  },
  maxImageBytes: 5 * 1024 * 1024,
};

if (!config.apiKey) {
  throw new Error('SOAT_GATEWAY_API_KEY no configurada (ver .env.example).');
}
