# Plan de estudio — Proyecto SOAT (lectura de placas por cámara)

## Contexto
Se necesita una app móvil donde el usuario toma una foto de la placa de un auto con la cámara del teléfono, la app reconoce los caracteres alfanuméricos (OCR / ALPR) y muestra el número de placa. Este documento **no contiene código**: define el setup del repositorio y compara alternativas para decidir la arquitectura antes de implementar.

El directorio `/Users/mark/Desktop/WorkSpace/soat` está vacío; se parte desde cero.

---

## 1. Setup del repositorio (lo único que se ejecutará tras aprobar)
1. `git init -b main` en `/Users/mark/Desktop/WorkSpace/soat`.
2. Crear `README.md` (descripción del proyecto) y `.gitignore` básico; commit inicial en `main`.
3. Crear rama `dev` desde `main` (`git branch dev`) y quedar trabajando en `dev`.
4. Conectar el remoto GitHub: `git remote add origin https://github.com/QuanticaSoft/soat.git`.
   - Antes, revisar si el repo remoto ya tiene commits (README/licencia creados desde GitHub): si los tiene, hacer `git pull origin main` (o `--allow-unrelated-histories`) para no sobrescribir nada; nunca `push --force`.
5. Publicar ambas ramas: `git push -u origin main` y `git push -u origin dev`.
6. Flujo propuesto: features en `feature/*` → PR a `dev` → cuando está estable, PR `dev` → `main` (producción). Opcional: proteger `main` en GitHub (requerir PR).
7. Opcional: guardar este estudio como `docs/estudio-alternativas.md` en `dev`.

Verificación: `git branch -a` muestra `main`, `dev`, `origin/main` y `origin/dev`; en GitHub (QuanticaSoft/soat) aparecen ambas ramas con el commit inicial.

---

## 2. Flujo funcional
```
Cámara → Foto → (opcional) Detectar/recortar la placa → OCR → Limpieza + validación con regex → Mostrar placa (editable por el usuario)
```
Claves para buena precisión independientemente del motor:
- **Guía visual en la cámara** (recuadro donde encuadrar la placa) → recortar sólo esa zona. Esto mejora más la precisión que cambiar de motor.
- **Post-procesado**: quitar espacios/guiones, mayúsculas, corregir confusiones típicas (O↔0, I↔1, B↔8, S↔5) según la posición esperada en el formato de placa del país.
- **Validar con regex** del formato de placa local y permitir corrección manual.

---

## 3. Alternativas de reconocimiento

### A. OCR on-device con Google ML Kit Text Recognition v2 ⭐ (recomendada para MVP)
- Gratis, funciona **sin internet**, tiempo real en script latino (doc oficial ML Kit).
- Android: versión *unbundled* (~260 KB, modelo vía Play Services) o *bundled* (~4 MB). iOS: ~38 MB por script.
- Integración disponible en Flutter (`google_mlkit_text_recognition`) y React Native (`@react-native-ml-kit/text-recognition`).
- **Pros**: costo cero, privacidad (la imagen no sale del teléfono), rápido, sin backend.
- **Contras**: es OCR genérico (no sabe qué es una placa: lee también marcos, nombres de concesionaria, etc.) → depende del recorte + regex. Requiere app nativa (no web pura).

### B. Apple Vision (iOS) + ML Kit (Android)
- Pros: Vision es nativo y muy preciso en iOS, sin peso extra.
- Contras: dos implementaciones distintas; más mantenimiento. Sólo vale la pena si se desarrolla nativo (Swift/Kotlin).

### C. Tesseract (Tesseract.js en PWA/web, o Tesseract en servidor)
- Permite `tessedit_char_whitelist` (limitar a A-Z0-9) y modo de segmentación de una sola línea.
- **Pros**: open source, gratis, funciona en navegador (PWA, sin publicar en tiendas).
- **Contras**: precisión notablemente menor con fotos reales (ángulo, reflejos, tornillos, sombras); necesita preprocesado (escala de grises, binarización, recorte). Más lento en móvil.

### D. Pipeline ALPR open source propio (detector + OCR especializado)
- Detector de placas (p. ej. YOLO entrenado en placas) + OCR especializado en placas (p. ej. modelos tipo *fast-plate-ocr*, PaddleOCR) en un backend Python o exportado a TFLite/ONNX en el móvil.
- **Pros**: la mayor precisión posible sin pagar; detecta la placa automáticamente aunque la foto no esté encuadrada; control total.
- **Contras**: mayor complejidad (ML, entrenamiento/ajuste con placas del país, servidor o conversión de modelos). Excesivo para un MVP.

### E. API especializada en ALPR (p. ej. Plate Recognizer, OpenALPR Cloud)
- **Pros**: precisión muy alta, detecta placa + región, mínima implementación.
- **Contras**: requiere internet; capa gratuita limitada (cupo mensual) y luego de pago; la imagen sale del dispositivo; dependencia de un proveedor. API key debe ir en un backend, no en la app.

### F. IA multimodal (LLM con visión: Gemini, Claude, GPT)
- Se envía la foto con una instrucción tipo "devuelve sólo el número de placa en formato X".
- **Pros**: muy robusta ante fotos difíciles, entiende contexto (ignora texto que no es la placa), cero entrenamiento.
- **Contras**: requiere internet, latencia de 1–3 s, costo por llamada (salvo capa gratuita), posibles "alucinaciones" → siempre validar con regex; privacidad de imágenes. API key en backend.

### Tabla resumen
| Opción | Costo | Offline | Precisión placas | Complejidad |
|---|---|---|---|---|
| A. ML Kit | Gratis | Sí | Buena (con recorte+regex) | Baja |
| B. Vision + ML Kit | Gratis | Sí | Buena/Muy buena | Media |
| C. Tesseract | Gratis | Sí | Regular | Baja/Media |
| D. ALPR propio | Gratis (infra aparte) | Posible | Muy alta | Alta |
| E. API ALPR | Freemium | No | Muy alta | Baja |
| F. LLM visión | Freemium/pago | No | Muy alta | Baja |

---

## 4. ¿Podemos usar una IA gratis? ¿Cómo?
Sí, de tres formas:
1. **IA on-device gratuita (ML Kit)** — ya es un modelo de IA (red neuronal) que corre en el teléfono, sin costo ni límites. Es la forma más "gratis" real.
2. **Modelos open source** (YOLO + OCR de placas, PaddleOCR) — gratis, pero se paga en esfuerzo/infraestructura.
3. **Capas gratuitas de APIs en la nube** — p. ej. Google Gemini (AI Studio) ofrece un tier gratuito con límites de peticiones; Plate Recognizer tiene un cupo mensual gratuito. Funcionamiento: la app envía la foto a **nuestro backend** (p. ej. una función serverless), éste llama a la API con la key guardada como secreto y devuelve el texto. Las condiciones/límites de los tiers gratuitos cambian: verificarlas al momento de implementar, y considerar que en algunos tiers gratuitos los datos pueden usarse para mejorar el servicio.

## 5. Decisiones tomadas
| Tema | Decisión |
|---|---|
| Framework | **Flutter** (Android + iOS con un solo código) |
| País / formato | **Bolivia**: formato `1234ABC` (3–4 dígitos + 3 letras) → regex base `^\d{3,4}[A-Z]{3}$` (ajustar con fotos reales) |
| Internet | Permitido; la prioridad es **eficiencia** (precisión + rapidez) |
| Backend | **PHP** + **PostgreSQL** en servidor propio |
| Alcance | Incremental: 1) mostrar placa → 2) guardar en backend → 3) consultar estado SOAT (pagado / no pagado) |

**Corrección por posición (Bolivia)**: los primeros 3–4 caracteres deben ser dígitos (O→0, I→1, B→8, S→5, Z→2) y los últimos 3 deben ser letras (0→O, 1→I, 8→B, 5→S, 2→Z). Esto convierte errores típicos de OCR en lecturas válidas.

## 6. Arquitectura recomendada y fases

**Motor de reconocimiento (híbrido, optimizado para eficiencia):**
1. **ML Kit on-device** (plugin Flutter `google_mlkit_text_recognition`) sobre el recorte del recuadro guía → respuesta en milisegundos, gratis.
2. Post-procesado + regex Bolivia. Si es válido → se muestra directamente.
3. Si **no** pasa la regex → se envía la foto al backend PHP, que llama a un **LLM con visión (tier gratuito de Gemini)** con la API key guardada en el servidor, y devuelve la placa (también validada con regex).
4. Siempre se muestra la placa en un campo **editable** para que el usuario confirme o corrija.

Así, la mayoría de las lecturas son instantáneas y la IA en la nube sólo se usa para los casos difíciles (ahorra cuota gratuita y latencia).

### Fase 1 — Leer y mostrar (sólo app Flutter)
- Pantalla de cámara con recuadro guía → captura → recorte → ML Kit → corrección + regex → mostrar resultado.
- Paquetes a evaluar (consultar Context7 y pedir aprobación antes de agregarlos): `camera`, `google_mlkit_text_recognition`, `image` (recorte).
- Opcional en esta fase: fallback a Gemini (puede hacerse desde la Fase 2, cuando exista el backend, para no exponer la API key en la app).

### Fase 2 — Guardar en el backend (PHP + PostgreSQL)
- API REST en **PHP puro con PDO (`pdo_pgsql`)**: despliegue simple subiendo archivos al servidor.
  - `POST /api/soat/lecturas` → guarda placa, fecha/hora, origen (mlkit/llm), usuario/dispositivo.
  - `POST /api/soat/reconocer` → fallback con Gemini (la API key en un archivo de configuración fuera de `public_html` o como variable de entorno del servidor).
- Base de datos: crear un **schema `soat`** en la base existente (p. ej. tabla `soat.lecturas`) para no mezclar con las tablas existentes. Antes de crearlo, revisar el contenido actual de la base y confirmar permisos de `CREATE SCHEMA`.
- Seguridad: HTTPS, token/API key de la app, validación de la placa en el servidor, consultas preparadas (PDO).
- Verificar en el servidor: versión de PHP, extensión `pdo_pgsql` y `curl` habilitadas (con `phpinfo()` temporal).
- El código PHP vivirá en el mismo repositorio, en `/backend` (la app Flutter en `/app`).

### Fase 3 — Consultar estado del SOAT (pagado / no pagado)
- Por investigar: en Bolivia el SOAT es administrado por la entidad pública **UNIVIDA**. Hay que averiguar si existe una **API oficial** o un convenio de acceso a datos. Si sólo hay un formulario web, evaluar los términos de uso antes de automatizar consultas (el scraping puede no estar permitido).
- La consulta se haría **desde el backend PHP** (no desde la app), guardando el resultado y la fecha de consulta.

### Futuro (opcional)
- Si crece el volumen, evaluar un pipeline ALPR propio (opción D) o una API ALPR especializada.

## 7. Verificación
- **Repo**: `git branch -a` muestra `main`/`dev` locales y en `origin` (GitHub QuanticaSoft/soat).
- **Precisión**: set de **30–50 fotos reales de placas bolivianas** (día/noche, ángulos, sucias). Medir el % de aciertos exactos de ML Kit solo vs. ML Kit + fallback Gemini, y la latencia de cada uno. Esto confirma la regex y las correcciones por posición.
- **Fase 1**: probar en un teléfono físico Android (y en iOS si hay Mac + dispositivo).
- **Fase 2**: probar los endpoints con `curl` contra el backend y verificar los registros en `soat.lecturas`.

## 8. Próximo paso inmediato tras aprobar
Sólo el setup del repositorio (sección 1) y guardar este estudio en `docs/estudio-alternativas.md` en la rama `dev`. **No se escribe código de la app** hasta que lo indiques.
