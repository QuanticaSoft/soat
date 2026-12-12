<?php

declare(strict_types=1);

require_once __DIR__ . '/lib/bootstrap.php';

$body = requireAppRequest($config);

$id = Validation::id($body['id'] ?? null);
$finalPlate = Validation::plate($body['finalPlate'] ?? null);
if ($id === null || $finalPlate === null) {
    Response::json(['status' => 'invalid', 'message' => 'Placa inválida.'], 400);
}

$result = GatewayClient::fromConfig($config)->confirmarLectura($id, $finalPlate);
Response::json($result, gatewayHttpStatus($result));
