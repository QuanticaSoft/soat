import { timingSafeEqual } from 'node:crypto';
import { config } from './config.js';

// Solo el PHP del hosting llama a este gateway (a través del túnel SSH);
// la app nunca habla con él directamente.
export function requireApiKey(req, res, next) {
  const header = req.get('authorization') || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : '';

  if (!safeEqual(token, config.apiKey)) {
    return res.status(401).json({ status: 'error', message: 'No autorizado.' });
  }
  next();
}

function safeEqual(a, b) {
  const bufA = Buffer.from(a);
  const bufB = Buffer.from(b);
  return bufA.length === bufB.length && timingSafeEqual(bufA, bufB);
}
