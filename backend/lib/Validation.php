<?php

declare(strict_types=1);

final class Validation
{
    // Mismo límite que el gateway (5 MB por imagen), medido sobre el base64.
    private const MAX_IMAGE_BASE64_LENGTH = 7 * 1024 * 1024;

    public static function appToken(mixed $token, string $expected): bool
    {
        return is_string($token) && $expected !== '' && hash_equals($expected, $token);
    }

    public static function imageBase64(mixed $data): ?string
    {
        if (!is_string($data) || $data === '' || strlen($data) > self::MAX_IMAGE_BASE64_LENGTH) {
            return null;
        }
        return base64_decode($data, true) === false ? null : $data;
    }

    public static function id(mixed $value): ?int
    {
        $id = filter_var($value, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
        return $id === false ? null : $id;
    }

    // Mismo formato que la app y el gateway: 3–4 dígitos + 3 letras.
    public static function plate(mixed $plate): ?string
    {
        if (!is_string($plate)) {
            return null;
        }
        $normalized = preg_replace('/[^A-Z0-9]/', '', strtoupper($plate));
        return preg_match('/^\d{3,4}[A-Z]{3}$/', $normalized) ? $normalized : null;
    }
}
