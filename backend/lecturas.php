<?php

declare(strict_types=1);

require_once __DIR__ . '/lib/bootstrap.php';

$body = requireAppRequest($config);

$photo = Validation::imageBase64($body['photoBase64'] ?? null);
$crop = Validation::imageBase64($body['cropBase64'] ?? null);
if ($photo === null || $crop === null || ($body['mimeType'] ?? null) !== 'image/jpeg') {
    Response::json(['status' => 'invalid', 'message' => 'Imágenes inválidas: JPEG de hasta 5 MB.'], 400);
}
if (!is_array($body['mlkit'] ?? null) || !is_string($body['appVersion'] ?? null)) {
    Response::json(['status' => 'invalid', 'message' => 'Lectura inválida.'], 400);
}

// Por IP y sin cooldown (se toman varias fotos seguidas): solo frena un abuso
// grosero antes de gastar la cuota de Gemini.
$limiter = new RateLimiter($config['data_dir'] . '/lecturas_rate_limit.sqlite', 0, $config['lecturas_max_per_hour']);
$ip = $_SERVER['REMOTE_ADDR'] ?? 'unknown';
if ($limiter->checkAndRecord("ip:{$ip}", $ip) !== null) {
    Response::json(['status' => 'rateLimited', 'message' => 'Demasiadas lecturas. Intenta más tarde.'], 429);
}

$result = GatewayClient::fromConfig($config)->registrarLectura([
    'photoBase64' => $photo,
    'cropBase64' => $crop,
    'mimeType' => 'image/jpeg',
    'mlkit' => $body['mlkit'],
    'appVersion' => $body['appVersion'],
]);
Response::json($result, gatewayHttpStatus($result));
