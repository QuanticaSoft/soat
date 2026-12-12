<?php

declare(strict_types=1);

require_once __DIR__ . '/lib/bootstrap.php';
require_once __DIR__ . '/lib/ReviewAuth.php';

ReviewAuth::start();
if (!ReviewAuth::isLoggedIn()) {
    http_response_code(401);
    exit;
}
session_write_close();

$id = Validation::id($_GET['id'] ?? null);
$tipo = $_GET['tipo'] ?? '';
if ($id === null || !in_array($tipo, ['foto', 'recorte'], true)) {
    http_response_code(400);
    exit;
}

$image = GatewayClient::fromConfig($config)->imagen($id, $tipo);
if ($image === null) {
    http_response_code(404);
    exit;
}

header('Content-Type: ' . $image['mime']);
header('Cache-Control: private, max-age=86400');
echo $image['data'];
