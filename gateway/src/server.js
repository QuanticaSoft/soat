import 'dotenv/config';
import express from 'express';
import { GoogleGenAI } from '@google/genai';
import { config } from './config.js';
import { pool } from './db.js';
import { requireApiKey } from './auth.js';
import { normalizePlate } from './plates.js';
import { createLecturasService } from './lecturasService.js';
import {
  validateImage,
  validateMlkit,
  validateAppVersion,
  validateId,
  validatePaging,
} from './validation.js';

const IMAGE_TYPES = ['foto', 'recorte'];

const lecturas = createLecturasService({
  pool,
  ai: config.gemini.apiKey ? new GoogleGenAI({ apiKey: config.gemini.apiKey }) : null,
  models: config.gemini.models,
});

const app = express();
// La foto y el recorte llegan en base64 dentro del JSON (~33% más que el binario).
app.use(express.json({ limit: '8mb' }));

const invalid = (res, message) => res.status(400).json({ status: 'invalid', message });

app.post('/gateway/lecturas', requireApiKey, async (req, res, next) => {
  try {
    const body = req.body ?? {};
    const photo = validateImage(body.photoBase64, body.mimeType, config.maxImageBytes);
    const crop = validateImage(body.cropBase64, body.mimeType, config.maxImageBytes);
    const mlkit = validateMlkit(body.mlkit);
    const appVersion = validateAppVersion(body.appVersion);
    if (!photo || !crop || !mlkit || !appVersion) {
      return invalid(res, 'Lectura inválida.');
    }
    res.json(await lecturas.registrar({ photo, crop, mlkit, appVersion }));
  } catch (err) {
    next(err);
  }
});

app.post('/gateway/lecturas/:id/confirmar', requireApiKey, async (req, res, next) => {
  try {
    const id = validateId(req.params.id);
    const finalPlate = normalizePlate(req.body?.finalPlate);
    if (!id || !finalPlate) return invalid(res, 'Placa inválida.');

    const result = await lecturas.confirmar(id, finalPlate);
    res.status(result.status === 'notFound' ? 404 : 200).json(result);
  } catch (err) {
    next(err);
  }
});

app.get('/gateway/lecturas', requireApiKey, async (req, res, next) => {
  try {
    res.json(await lecturas.listar(validatePaging(req.query.limit, req.query.offset)));
  } catch (err) {
    next(err);
  }
});

app.get('/gateway/lecturas/:id/imagen/:tipo', requireApiKey, async (req, res, next) => {
  try {
    const id = validateId(req.params.id);
    const { tipo } = req.params;
    if (!id || !IMAGE_TYPES.includes(tipo)) return invalid(res, 'Imagen inválida.');

    const image = await lecturas.imagen(id, tipo);
    if (!image) return res.status(404).json({ status: 'notFound' });
    res.type(image.mime).send(image.data);
  } catch (err) {
    next(err);
  }
});

// Sin autenticación: solo confirma que el proceso está vivo.
app.get('/gateway/health', (req, res) => {
  res.json({ status: 'ok' });
});

app.use((err, req, res, next) => {
  // express.json marca con 400/413 los cuerpos malformados o demasiado grandes.
  if (err.status >= 400 && err.status < 500) {
    return res.status(err.status).json({ status: 'invalid', message: 'Petición inválida.' });
  }
  console.error(err);
  res.status(500).json({ status: 'error', message: 'Error interno del gateway.' });
});

// Solo loopback: desde afuera se llega únicamente por el túnel SSH inverso
// que publica este puerto en el 127.0.0.1 del hosting.
app.listen(config.port, '127.0.0.1', () => {
  console.log(`soat-gateway escuchando en 127.0.0.1:${config.port}`);
});
