<?php

declare(strict_types=1);

require_once __DIR__ . '/Response.php';
require_once __DIR__ . '/Validation.php';
require_once __DIR__ . '/RateLimiter.php';
require_once __DIR__ . '/GatewayClient.php';

$config = require __DIR__ . '/../config.php';

// Lee el body JSON y exige el token de la app. El token va en el body porque
// Apache no reenvía el header Authorization bajo PHP-FPM sin CGIPassAuth.
function requireAppRequest(array $config): array
{
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
        Response::error('Método no permitido.', 405);
    }
    $body = json_decode(file_get_contents('php://input') ?: '', true);
    if (!is_array($body) || !Validation::appToken($body['token'] ?? null, $config['app_token'])) {
        Response::json(['status' => 'invalid', 'message' => 'Token de la app inválido.'], 401);
    }
    return $body;
}

function gatewayHttpStatus(array $result): int
{
    $byStatus = ['invalid' => 400, 'notFound' => 404, 'error' => 502];
    return $byStatus[$result['status'] ?? 'error'] ?? 200;
}
