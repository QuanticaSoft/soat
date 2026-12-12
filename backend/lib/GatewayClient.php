<?php

declare(strict_types=1);

// Cliente hacia soat-gateway (Raspberry Pi), publicado en 127.0.0.1:4200 de
// este servidor por el túnel SSH inverso "soat-tunnel".
final class GatewayClient
{
    public function __construct(
        private readonly string $baseUrl,
        private readonly string $apiKey,
    ) {
    }

    public static function fromConfig(array $config): self
    {
        return new self($config['gateway_base_url'], $config['gateway_api_key']);
    }

    public function registrarLectura(array $lectura): array
    {
        // Gemini tarda unos segundos y el gateway reintenta si está saturado
        // (hasta ~40 s), así que se espera más que en el resto de llamadas.
        return $this->json('POST', '/gateway/lecturas', $lectura, timeoutSeconds: 60);
    }

    public function confirmarLectura(int $id, string $finalPlate): array
    {
        return $this->json('POST', "/gateway/lecturas/{$id}/confirmar", ['finalPlate' => $finalPlate]);
    }

    public function listarLecturas(int $limit, int $offset): array
    {
        return $this->json('GET', '/gateway/lecturas?' . http_build_query(['limit' => $limit, 'offset' => $offset]));
    }

    /** @return array{mime: string, data: string}|null */
    public function imagen(int $id, string $tipo): ?array
    {
        [$status, $body, $contentType] = $this->request('GET', "/gateway/lecturas/{$id}/imagen/{$tipo}");
        if ($status !== 200 || $body === null) {
            return null;
        }
        return ['mime' => $contentType ?: 'image/jpeg', 'data' => $body];
    }

    private function json(string $method, string $path, ?array $payload = null, int $timeoutSeconds = 10): array
    {
        [$status, $body] = $this->request($method, $path, $payload, $timeoutSeconds);
        if ($body === null) {
            return ['status' => 'error', 'message' => 'Gateway no disponible.'];
        }
        $decoded = json_decode($body, true);
        return is_array($decoded) ? $decoded : ['status' => 'error', 'message' => 'Respuesta inválida del gateway.'];
    }

    /** @return array{0: int, 1: ?string, 2: ?string} */
    private function request(string $method, string $path, ?array $payload = null, int $timeoutSeconds = 10): array
    {
        $ch = curl_init(rtrim($this->baseUrl, '/') . $path);
        $headers = ['Authorization: Bearer ' . $this->apiKey];
        $options = [
            CURLOPT_CUSTOMREQUEST => $method,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => $timeoutSeconds,
        ];
        if ($payload !== null) {
            $headers[] = 'Content-Type: application/json';
            $options[CURLOPT_POSTFIELDS] = json_encode($payload);
        }
        $options[CURLOPT_HTTPHEADER] = $headers;
        curl_setopt_array($ch, $options);

        $raw = curl_exec($ch);
        $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
        $contentType = curl_getinfo($ch, CURLINFO_CONTENT_TYPE) ?: null;
        curl_close($ch);

        if ($raw === false) {
            error_log('soat: gateway no disponible en ' . $path);
            return [0, null, null];
        }
        return [$status, $raw, $contentType];
    }
}
