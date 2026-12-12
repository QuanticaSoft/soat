<?php

declare(strict_types=1);

// Define la contraseña de revisar.php guardando su hash en config.local.php.
// Uso en el hosting:  php bin/set-review-password.php
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

$configFile = __DIR__ . '/../config.local.php';
if (!is_file($configFile)) {
    fwrite(STDERR, "No existe config.local.php (ver README).\n");
    exit(1);
}

// Sin eco en la terminal para que la contraseña no quede en pantalla.
system('stty -echo');
echo 'Nueva contraseña de revisión: ';
$password = trim((string) fgets(STDIN));
echo "\nRepetir contraseña: ";
$repeat = trim((string) fgets(STDIN));
system('stty echo');
echo "\n";

if (strlen($password) < 10) {
    fwrite(STDERR, "Usa al menos 10 caracteres.\n");
    exit(1);
}
if ($password !== $repeat) {
    fwrite(STDERR, "Las contraseñas no coinciden.\n");
    exit(1);
}

$hash = password_hash($password, PASSWORD_DEFAULT);
$content = file_get_contents($configFile);
$updated = preg_replace(
    "/('review_password_hash'\\s*=>\\s*)'[^']*'/",
    '${1}' . var_export($hash, true),
    $content,
    1,
    $count,
);
if ($count !== 1) {
    fwrite(STDERR, "No encontré 'review_password_hash' en config.local.php.\n");
    exit(1);
}
file_put_contents($configFile, $updated);
echo "Contraseña de revisión actualizada.\n";
