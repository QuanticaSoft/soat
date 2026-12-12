import { normalizePlate } from './plates.js';

const ALLOWED_MIME_TYPES = ['image/jpeg'];
const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/;

export function validateImage(base64, mimeType, maxBytes) {
  if (typeof base64 !== 'string' || !BASE64.test(base64)) return null;
  if (!ALLOWED_MIME_TYPES.includes(mimeType)) return null;
  const buffer = Buffer.from(base64, 'base64');
  if (buffer.length === 0 || buffer.length > maxBytes) return null;
  return buffer;
}

// Lo que leyó ML Kit en el teléfono. `plate` puede ser null (no detectó nada).
export function validateMlkit(mlkit) {
  if (typeof mlkit !== 'object' || mlkit === null) return null;
  const { plate, rawText, corrections, elapsedMs } = mlkit;

  const normalizedPlate = plate == null ? null : normalizePlate(plate);
  if (plate != null && !normalizedPlate) return null;
  if (typeof rawText !== 'string' || rawText.length > 4000) return null;
  if (!isIntInRange(corrections, 0, 10)) return null;
  if (!isIntInRange(elapsedMs, 0, 120000)) return null;

  return { plate: normalizedPlate, rawText, corrections, elapsedMs };
}

export function validateAppVersion(value) {
  return typeof value === 'string' && value.length > 0 && value.length <= 32 ? value : null;
}

export function validateId(value) {
  const id = Number(value);
  return Number.isInteger(id) && id > 0 ? id : null;
}

export function validatePaging(limit, offset) {
  const l = Number(limit ?? 50);
  const o = Number(offset ?? 0);
  return {
    limit: Number.isInteger(l) && l > 0 && l <= 200 ? l : 50,
    offset: Number.isInteger(o) && o >= 0 ? o : 0,
  };
}

function isIntInRange(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max;
}
