<?php

declare(strict_types=1);

// Login por formulario + sesión PHP para la página de revisión.
final class ReviewAuth
{
    private const SESSION_KEY = 'soat_review_ok';

    public static function start(): void
    {
        session_name('soat_review');
        session_set_cookie_params([
            'path' => dirname($_SERVER['SCRIPT_NAME']) . '/',
            'secure' => true,
            'httponly' => true,
            'samesite' => 'Strict',
        ]);
        session_start();
    }

    public static function isLoggedIn(): bool
    {
        return ($_SESSION[self::SESSION_KEY] ?? false) === true;
    }

    public static function login(string $password, string $passwordHash): bool
    {
        if ($passwordHash === '' || !password_verify($password, $passwordHash)) {
            return false;
        }
        session_regenerate_id(true);
        $_SESSION[self::SESSION_KEY] = true;
        return true;
    }

    public static function logout(): void
    {
        $_SESSION = [];
        session_destroy();
    }
}
