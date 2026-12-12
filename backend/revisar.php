<?php

declare(strict_types=1);

require_once __DIR__ . '/lib/bootstrap.php';
require_once __DIR__ . '/lib/ReviewAuth.php';

ReviewAuth::start();

$loginError = false;
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (isset($_POST['logout'])) {
        ReviewAuth::logout();
    } elseif (!ReviewAuth::login((string) ($_POST['password'] ?? ''), $config['review_password_hash'])) {
        $loginError = true;
        // Frena la fuerza bruta sin necesitar otra tabla.
        sleep(1);
    }
    if (!$loginError) {
        header('Location: ' . strtok($_SERVER['REQUEST_URI'], '?'));
        exit;
    }
}

function e(mixed $value): string
{
    return htmlspecialchars((string) $value, ENT_QUOTES, 'UTF-8');
}

function percent(int $part, int $total): string
{
    return $total > 0 ? round($part * 100 / $total) . '%' : '—';
}

function plateCell(?string $plate, ?string $final): string
{
    if ($plate === null) {
        return '<td class="none">—</td>';
    }
    $class = $final === null ? '' : ($plate === $final ? 'ok' : 'bad');
    return '<td class="plate ' . $class . '">' . e($plate) . '</td>';
}

$pageSize = 50;
$offset = max(0, (int) ($_GET['offset'] ?? 0));
$data = ReviewAuth::isLoggedIn()
    ? GatewayClient::fromConfig($config)->listarLecturas($pageSize, $offset)
    : null;
?>
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>SOAT · Revisión de lecturas</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 0; padding: 16px; background: #f6f7f9; color: #1d2433; }
  h1 { font-size: 1.3rem; margin: 0 0 16px; }
  .summary { display: flex; gap: 12px; flex-wrap: wrap; margin-bottom: 16px; }
  .tile { background: #fff; border-radius: 8px; padding: 12px 16px; min-width: 140px; box-shadow: 0 1px 2px #0001; }
  .tile b { display: block; font-size: 1.4rem; }
  table { border-collapse: collapse; width: 100%; background: #fff; box-shadow: 0 1px 2px #0001; }
  th, td { padding: 8px; border-bottom: 1px solid #e4e7ec; text-align: left; vertical-align: top; font-size: .9rem; }
  th { background: #eef0f4; position: sticky; top: 0; }
  img { border-radius: 4px; display: block; }
  .thumb { width: 160px; }
  .crop { width: 200px; }
  .plate { font-family: ui-monospace, monospace; font-weight: 700; letter-spacing: 1px; }
  .ok { background: #e3f6e8; color: #116329; }
  .bad { background: #fde8e8; color: #a11d1d; }
  .none, .muted { color: #8a93a6; }
  pre { margin: 0; white-space: pre-wrap; font-size: .8rem; max-width: 220px; }
  .pager { margin: 16px 0; display: flex; gap: 12px; }
  form.login { max-width: 320px; margin: 80px auto; background: #fff; padding: 24px; border-radius: 8px; }
  input[type=password] { width: 100%; padding: 8px; margin: 8px 0 12px; box-sizing: border-box; }
  .error { color: #a11d1d; }
</style>
</head>
<body>
<?php if (!ReviewAuth::isLoggedIn()): ?>
  <form class="login" method="post">
    <h1>SOAT · Revisión</h1>
    <?php if ($loginError): ?><p class="error">Contraseña incorrecta.</p><?php endif; ?>
    <label>Contraseña <input type="password" name="password" autofocus required></label>
    <button type="submit">Entrar</button>
  </form>
<?php elseif (($data['status'] ?? '') !== 'ok'): ?>
  <h1>SOAT · Revisión de lecturas</h1>
  <p class="error">No se pudo consultar el gateway: <?= e($data['message'] ?? 'error desconocido') ?>.
    Revisa que el túnel soat-tunnel y soat-gateway estén activos en la Raspberry Pi.</p>
<?php else:
    $r = $data['resumen'];
    $confirmadas = (int) $r['confirmadas'];
?>
  <h1>SOAT · Revisión de lecturas</h1>
  <div class="summary">
    <div class="tile">Lecturas<b><?= e($r['total']) ?></b></div>
    <div class="tile">Confirmadas<b><?= e($confirmadas) ?></b></div>
    <div class="tile">Aciertos ML Kit<b><?= percent((int) $r['mlkit_aciertos'], $confirmadas) ?></b></div>
    <div class="tile">Aciertos Gemini<b><?= percent((int) $r['llm_aciertos'], $confirmadas) ?></b></div>
    <div class="tile">ML Kit promedio<b><?= $r['mlkit_ms_promedio'] === null ? '—' : e($r['mlkit_ms_promedio']) . ' ms' ?></b></div>
    <div class="tile">Gemini promedio<b><?= $r['llm_ms_promedio'] === null ? '—' : e($r['llm_ms_promedio']) . ' ms' ?></b></div>
  </div>
  <p class="muted">Los porcentajes se calculan sobre las lecturas confirmadas por el usuario.</p>

  <table>
    <thead>
      <tr>
        <th>#</th><th>Foto</th><th>Recorte</th><th>Confirmada</th><th>ML Kit</th><th>Gemini</th><th>Texto OCR</th><th>Detalle</th>
      </tr>
    </thead>
    <tbody>
    <?php foreach ($data['lecturas'] as $l): $id = (int) $l['id']; $final = $l['final_plate']; ?>
      <tr>
        <td><?= $id ?></td>
        <td><a href="imagen.php?id=<?= $id ?>&amp;tipo=foto" target="_blank"><img class="thumb" loading="lazy" src="imagen.php?id=<?= $id ?>&amp;tipo=foto" alt="Foto <?= $id ?>"></a></td>
        <td><img class="crop" loading="lazy" src="imagen.php?id=<?= $id ?>&amp;tipo=recorte" alt="Recorte <?= $id ?>"></td>
        <td class="plate"><?= $final === null ? '<span class="none">sin confirmar</span>' : e($final) ?></td>
        <?= plateCell($l['mlkit_plate'], $final) ?>
        <?= plateCell($l['llm_plate'], $final) ?>
        <td><pre><?= e($l['mlkit_raw_text'] === '' ? '(vacío)' : $l['mlkit_raw_text']) ?></pre></td>
        <td class="muted">
          <?= e(date('d/m H:i', strtotime($l['created_at']))) ?><br>
          ML Kit: <?= e($l['mlkit_ms']) ?> ms, <?= e($l['mlkit_corrections']) ?> corr.<br>
          <?php if ($l['llm_error'] !== null): ?>
            Gemini: <span class="error">error <?= e($l['llm_error']) ?></span>
          <?php else: ?>
            Gemini: <?= e($l['llm_ms']) ?> ms (<?= e($l['llm_model']) ?>)
          <?php endif; ?>
          <br>App <?= e($l['app_version']) ?>
        </td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table>

  <div class="pager">
    <?php if ($offset > 0): ?><a href="?offset=<?= max(0, $offset - $pageSize) ?>">← Más recientes</a><?php endif; ?>
    <?php if ($offset + $pageSize < (int) $r['total']): ?><a href="?offset=<?= $offset + $pageSize ?>">Más antiguas →</a><?php endif; ?>
  </div>
  <form method="post"><button name="logout" value="1">Cerrar sesión</button></form>
<?php endif; ?>
</body>
</html>
