<?php

/**
 * Adminer — alat cek isi database Connect, dijalankan **php-fpm di host**, bukan
 * server Node.
 *
 * Berkas ini hanya pembungkus: inti Adminer (berkas tunggal dari adminer.org atau
 * paket distro) tetap terpisah supaya bisa diperbarui sendiri tanpa menyentuh repo.
 * Server aplikasi (Node) sengaja **tidak** melayani `.php` — `serveStatic()` di
 * `src/server/main.ts` menolaknya — jadi satu-satunya jalan masuk adalah Nginx
 * (`location = /adminer.php` → php-fpm, lihat `docker/nginx.conf.example`).
 *
 * Pemasangan di VPS:
 *
 *   sudo apt install adminer php-fpm          # inti: /usr/share/adminer/adminer.php
 *   sudo mkdir -p /var/www/connect
 *   sudo cp admin_api/public/adminer.php /var/www/connect/adminer.php
 *   # lalu tambahkan blok `location = /adminer.php` di Nginx, reload, buka
 *   # https://<domain-admin>/adminer.php
 *
 * Alternatif tanpa paket distro: unduh berkas tunggal dari https://www.adminer.org/
 * dan simpan sebagai `adminer-core.php` di sebelah berkas ini (atau di
 * `/var/www/connect/adminer-core.php`). Lokasi lain bisa dipaksa lewat environment
 * php-fpm `ADMINER_CORE=/path/ke/adminer.php` (mis. `env[ADMINER_CORE] = …` di
 * pool www.conf).
 *
 * Login memakai kredensial Postgres dari `.env`: host `127.0.0.1` port `5433`
 * (compose hanya mem-publish database ke loopback), atau `db:5432` bila dijalankan
 * dari dalam jaringan compose.
 *
 * PERINGATAN: berkas ini sengaja dipasang **tanpa autentikasi tambahan**. Siapa pun
 * yang tahu URL-nya melihat halaman login Adminer, jadi lindungi di Nginx
 * (`auth_basic` + `allow`/`deny`) sebelum VPS dipakai untuk data sungguhan.
 */

declare(strict_types=1);

header('Cache-Control: no-store');
header('X-Robots-Tag: noindex, nofollow');
header('X-Frame-Options: DENY');
header('X-Content-Type-Options: nosniff');

/** Kandidat lokasi inti Adminer, berurutan dari yang paling spesifik. */
$coreCandidates = [];

$configured = getenv('ADMINER_CORE');
if (is_string($configured) && $configured !== '') {
    $coreCandidates[] = $configured;
}

// Berkas tunggal yang diletakkan di sebelah pembungkus ini.
$coreCandidates[] = __DIR__ . '/adminer-core.php';

// Paket Debian/Ubuntu (`apt install adminer`).
$coreCandidates[] = '/usr/share/adminer/adminer.php';
$coreCandidates[] = '/usr/share/adminer/latest/adminer.php';

// Paket yang menyimpan inti di direktorinya sendiri, mis. /usr/share/adminer/5.3.0/.
foreach (glob('/usr/share/adminer/*/adminer.php') ?: [] as $candidate) {
    $coreCandidates[] = $candidate;
}

$core = null;
foreach ($coreCandidates as $candidate) {
    if (is_file($candidate) && is_readable($candidate)) {
        $core = $candidate;
        break;
    }
}

if ($core === null) {
    // Path lengkap hanya ke log server: halaman publik tidak perlu membocorkan
    // struktur direktori mesin.
    error_log('adminer.php: inti Adminer tidak ditemukan. Dicoba: ' . implode(', ', $coreCandidates));

    http_response_code(503);
    header('Content-Type: text/html; charset=utf-8');
    echo <<<'HTML'
<!doctype html>
<html lang="id">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Adminer belum terpasang</title>
  </head>
  <body style="font-family: system-ui, sans-serif; margin: 4rem auto; max-width: 40rem; line-height: 1.6">
    <h1 style="font-size: 1.25rem">Adminer belum terpasang</h1>
    <p>Inti Adminer tidak ditemukan di server ini. Pilih salah satu:</p>
    <ol>
      <li>
        <code>sudo apt install adminer</code> (Debian/Ubuntu) — inti dipasang di
        <code>/usr/share/adminer/adminer.php</code>.
      </li>
      <li>
        Unduh berkas tunggal dari <a href="https://www.adminer.org/">adminer.org</a>, simpan
        sebagai <code>adminer-core.php</code> di direktori yang sama dengan halaman ini.
      </li>
    </ol>
    <p>Detail lokasi yang sudah dicoba tercatat di log php-fpm.</p>
  </body>
</html>
HTML;
    exit;
}

require $core;
