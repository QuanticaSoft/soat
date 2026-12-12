<?php

declare(strict_types=1);

// Sin variables de entorno: este código corre bajo el pool PHP-FPM compartido
// del hosting, cuyo entorno no controlamos sin sudo. Los secretos van en
// config.local.php (no versionado), que sobreescribe estos valores.
$defaults = [
    // SIN "/gateway" al final: GatewayClient ya agrega las rutas completas.
    'gateway_base_url' => 'http://127.0.0.1:4200',
    'gateway_api_key' => '',
    // Token compartido con la app (--dart-define=SOAT_APP_TOKEN).
    'app_token' => '',
    // Hash de la contraseña de revisar.php (password_hash, ver README).
    'review_password_hash' => '',
    'data_dir' => __DIR__ . '/data',
    'lecturas_max_per_hour' => 300,
];

$localOverridesFile = __DIR__ . '/config.local.php';
if (file_exists($localOverridesFile)) {
    $overrides = require $localOverridesFile;
    return array_replace_recursive($defaults, is_array($overrides) ? $overrides : []);
}

return $defaults;
