<?php

declare(strict_types=1);

// Primera línea de defensa contra abuso, antes de gastar cuota de Gemini en
// el gateway. Usa un SQLite propio: no comparte nada con otras bases del
// servidor.
final class RateLimiter
{
    private PDO $db;

    public function __construct(
        string $dbPath,
        private readonly int $cooldownSeconds,
        private readonly int $maxPerHour,
    ) {
        $isNew = !file_exists($dbPath);
        $this->db = new PDO('sqlite:' . $dbPath);
        $this->db->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
        if ($isNew) {
            $this->db->exec(
                'CREATE TABLE request_log (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    key TEXT NOT NULL,
                    ip TEXT NOT NULL,
                    created_at INTEGER NOT NULL
                )'
            );
            $this->db->exec('CREATE INDEX idx_key_time ON request_log(key, created_at)');
        }
    }

    /** Devuelve null si puede continuar, o los segundos de espera si está limitado. */
    public function checkAndRecord(string $key, string $ip): ?int
    {
        $now = time();

        $lastStmt = $this->db->prepare(
            'SELECT created_at FROM request_log WHERE key = :key ORDER BY created_at DESC LIMIT 1'
        );
        $lastStmt->execute(['key' => $key]);
        $last = $lastStmt->fetchColumn();

        if ($last !== false && ($now - (int) $last) < $this->cooldownSeconds) {
            return $this->cooldownSeconds - ($now - (int) $last);
        }

        $hourAgo = $now - 3600;
        $countStmt = $this->db->prepare(
            'SELECT COUNT(*) FROM request_log WHERE key = :key AND created_at > :since'
        );
        $countStmt->execute(['key' => $key, 'since' => $hourAgo]);
        if ((int) $countStmt->fetchColumn() >= $this->maxPerHour) {
            return 3600; // simplificado: reintentar pasada una hora
        }

        $this->db->prepare(
            'INSERT INTO request_log (key, ip, created_at) VALUES (:key, :ip, :now)'
        )->execute(['key' => $key, 'ip' => $ip, 'now' => $now]);

        return null;
    }
}
