#!/usr/bin/env bash
#
# Verifikasi end-to-end halaman /simulasi (lihat admin_api/PROGRESS.md).
#
# Yang diuji — seluruhnya lewat HTTP, sama seperti yang dilakukan island di browser:
#   1. izin halaman: tanpa sesi 401, role tanpa `simulation:run` 403, ops 200
#   2. pilihan penumpang/driver + titik pangkal peta                   → GET  /admin/simulation/options
#   3. langkah 1: permintaan **dibuat penumpang dari aplikasi mobile**  → POST /api/v1/orders
#      lalu staf mengambil permintaan itu                              → POST /admin/simulation/requests/{id}/attach
#      (permintaan yang sudah punya driver ditolak `ORDER_ALREADY_ASSIGNED`)
#   4. langkah 2: pilih driver + titik awal, ACC, rute penjemputan siap → POST …/actions assign_driver
#   5. langkah 3: pergerakan driver memajukan status otomatis          → POST …/actions move
#        · belum sampai  → driver_arriving
#        · sampai titik jemput (sisa ≤ 20 m) → driver_arrived
#   6. langkah 4: konfirmasi penjemputan → trip_started + rute tujuan   → POST …/actions pickup
#   7. langkah 5: driver bergerak ke titik tujuan                       → POST …/actions move
#   8. langkah 6/7 uang TUNAI:
#        · saldo driver 0 → ditolak DRIVER_BALANCE_INSUFFICIENT (driver harus top up dulu)
#        · setelah top up → selesai, saldo driver dipotong biaya layanan
#   9. langkah 6/7 uang CONNECTPAY:
#        · saldo penumpang terpotong sebesar total
#        · saldo driver bertambah `total − biaya layanan`
#  10. kanal realtime staf bisa minta tiket                           → POST /admin/orders/{id}/channel-ticket
#  11. jejak audit & ledger driver lengkap
#
# Pemakaian:
#   BASE_URL=https://connect-admin.faisaldwiki69.workers.dev scripts/check-simulation-flow.sh
#
# Exit code 0 = semua pemeriksaan lolos. Script ini MENULIS data: dua permintaan penumpang
# yang disimulasikan sampai selesai (memakai pelanggan `CUSTOMER_EMAIL`), satu permintaan
# manual yang dibatalkan, top up driver & penumpang, dan memindahkan posisi driver yang
# dipakai. Jalankan di luar jam sibuk.

set -euo pipefail

BASE_URL="${BASE_URL:-https://connect-admin.faisaldwiki69.workers.dev}"
STAFF_EMAIL="${STAFF_EMAIL:-ops@connect.id}"
STAFF_PASSWORD="${STAFF_PASSWORD:-Connect#2026}"
# Pembacaan audit log butuh izin `audit:read` yang hanya dimiliki admin.
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@connect.id}"
LIMITED_EMAIL="${LIMITED_EMAIL:-support@connect.id}"
# Kandidat penumpang "mobile": dipakai yang sedang tidak punya order aktif, supaya
# permintaan yang dikirim benar-benar permintaan baru dan order yang sedang ditangani staf
# lain (atau sedang diuji orang lain) tidak ikut tersentuh.
CUSTOMER_CANDIDATES="${CUSTOMER_CANDIDATES:-ayu@example.com,nadia@example.com,dimas@example.com}"
DRIVER_PHONE="${DRIVER_PHONE:-081298765401}"

# Sekitar Mataram (Lombok) — jauh dari data seed Bandung supaya jelas ini data percobaan.
PICKUP_LAT="-8.593581"
PICKUP_LNG="116.154842"
DROP_LAT="-8.597485"
DROP_LNG="116.216812"
DRIVER_START_LAT="-8.585000"
DRIVER_START_LNG="116.140000"

TOPUP_DRIVER=100000
TOPUP_CUSTOMER=150000

COOKIE_JAR="$(mktemp -d)/staff.cookies"
COOKIE_JAR_ADMIN="$(mktemp -d)/admin.cookies"
COOKIE_JAR_LIMITED="$(mktemp -d)/limited.cookies"

# Kalau script berhenti di tengah (assertion gagal), order percobaan akan tertinggal dalam
# keadaan berjalan dan memblokir penumpangnya pada percobaan berikutnya. Bersihkan lewat
# jalur pembatalan staf; kalau ordernya ternyata sudah selesai/dibatalkan, respons 409-nya
# memang diharapkan dan diabaikan.
cleanup_dangling_order() {
  [ -n "${ORDER_ID:-}" ] || return 0

  curl -sS -o /dev/null -X POST "$BASE_URL/api/v1/admin/orders/$ORDER_ID/cancel" \
    -b "$COOKIE_JAR" -H 'content-type: application/json' \
    -d "$(jq -nc '{reason:"bersih-bersih: order uji simulasi yang tertinggal"}')" || true
}

cleanup() {
  cleanup_dangling_order
  rm -rf "$(dirname "$COOKIE_JAR")" "$(dirname "$COOKIE_JAR_ADMIN")" "$(dirname "$COOKIE_JAR_LIMITED")"
}

trap cleanup EXIT

RESPONSE=""
STATUS=""
BODY=""

say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*" >&2; exit 1; }
check_eq() { [ "$2" = "$3" ] && pass "$1 = $2" || fail "$1: harap [$3], dapat [$2]"; }

send() {
  local method=$1 path=$2 cookie=$3 body=${4-}
  local args=(-sS -X "$method" "$BASE_URL$path" -w $'\n%{http_code}')
  [ -n "$cookie" ] && args+=(-b "$cookie")
  [ -n "$body" ] && args+=(-H 'content-type: application/json' -d "$body")

  RESPONSE="$(curl "${args[@]}")"
  STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
  BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
}

staff() { send "${1}" "${2}" "$COOKIE_JAR" "${3-}"; }
json() { printf '%s' "$BODY" | jq -r "$@"; }
expect_status() { check_eq "$1" "$STATUS" "$2"; }

# Koordinat dibandingkan sebagai angka, bukan sebagai tulisan: `-8.585` dan `-8.585000`
# adalah nilai yang sama walau jq mempertahankan bentuk aslinya saat mencetak.
check_coord() {
  local actual expected
  actual="$(printf '%.5f' "$2")"
  expected="$(printf '%.5f' "$3")"
  check_eq "$1" "$actual" "$expected"
}

login() {
  local jar=$1 email=$2
  local status
  status="$(curl -sS -c "$jar" -o /dev/null -w '%{http_code}' \
    -X POST "$BASE_URL/api/auth/login" \
    -H 'content-type: application/x-www-form-urlencoded' \
    --data "email=$(printf '%s' "$email" | jq -sRr @uri)&password=$(printf '%s' "$STAFF_PASSWORD" | jq -sRr @uri)")"
  [ "$status" = "303" ] || fail "login $email gagal (harap 303, dapat $status)"
}

say "1. Izin halaman simulasi"
send POST /api/v1/admin/simulation/orders "" "{}"
expect_status "tanpa sesi staf" 401

login "$COOKIE_JAR_LIMITED" "$LIMITED_EMAIL"
staff_limited() { send "${1}" "${2}" "$COOKIE_JAR_LIMITED" "${3-}"; }
staff_limited GET /api/v1/admin/simulation/options
expect_status "role tanpa simulation:run" 403

login "$COOKIE_JAR" "$STAFF_EMAIL"
login "$COOKIE_JAR_ADMIN" "$ADMIN_EMAIL"
admin_request() { send "${1}" "${2}" "$COOKIE_JAR_ADMIN" "${3-}"; }

staff GET /api/v1/admin/simulation/options
expect_status "role ops (simulation:run)" 200

say "2. Penumpang masuk dari aplikasi mobile + pilihan driver"

CUSTOMER_TOKEN=""
CUSTOMER_EMAIL=""

for candidate in ${CUSTOMER_CANDIDATES//,/ }; do
  token="$(curl -sS -X POST "$BASE_URL/api/v1/auth/login" \
    -H 'content-type: application/json' \
    -d "$(jq -nc --arg e "$candidate" --arg p "$STAFF_PASSWORD" '{email:$e,password:$p}')" \
    | jq -r '.data.access_token')"

  [ -n "$token" ] && [ "$token" != "null" ] || continue

  ORDERS="$(curl -sS "$BASE_URL/api/v1/orders?limit=20" -H "Authorization: Bearer $token")"
  active="$(printf '%s' "$ORDERS" | jq -r '[.data[] | select(.status!="completed" and .status!="cancelled")] | length')"
  waiting="$(printf '%s' "$ORDERS" | jq -r '[.data[] | select(.status=="pending" or .status=="searching_driver")] | length')"

  # Layak dipakai kalau penumpang bebas (bisa memesan baru) atau sudah punya permintaan
  # yang menunggu (bisa langsung diambil staf).
  if [ "$active" = "0" ] || [ "$waiting" -ge 1 ]; then
    CUSTOMER_EMAIL="$candidate"
    CUSTOMER_TOKEN="$token"
    break
  fi

  pass "penumpang $candidate punya perjalanan berjalan ($active) — dilewati"
done

[ -n "$CUSTOMER_TOKEN" ] \
  || fail "semua kandidat penumpang punya perjalanan berjalan; selesaikan dulu salah satunya"
pass "penumpang bisa login dari aplikasi mobile: $CUSTOMER_EMAIL"

CUSTOMER_ID="$(json --arg email "$CUSTOMER_EMAIL" '[.data.customers[] | select(.email==$email)][0].id')"
[ "$CUSTOMER_ID" != "null" ] || fail "penumpang $CUSTOMER_EMAIL tidak ada di daftar dashboard"
DRIVER_ID="$(json --arg phone "$DRIVER_PHONE" '[.data.drivers[] | select(.phone==$phone)][0].id // .data.drivers[0].id')"
CENTER_SOURCE="$(json '.data.default_center.source')"
SPEED="$(json '.data.speed_mps')"

[ "$CUSTOMER_ID" != "null" ] || fail "tidak ada penumpang untuk dipakai simulasi"
[ "$DRIVER_ID" != "null" ] || fail "tidak ada driver aktif untuk dipakai simulasi"
pass "penumpang $CUSTOMER_ID · driver $DRIVER_ID"
check_eq "kecepatan simulasi (m/detik)" "$SPEED" "5"
case "$CENTER_SOURCE" in
  driver|order|fallback) pass "titik pangkal peta dari: $CENTER_SOURCE" ;;
  *) fail "sumber titik pangkal tidak dikenal: $CENTER_SOURCE" ;;
esac

# ---------------------------------------------------------------------------
# Flow lengkap satu perjalanan. Memakai jalur yang sama dengan island di browser.
# ---------------------------------------------------------------------------
run_trip() {
  local payment=$1 label=$2

  say "$label — langkah 1: permintaan datang dari aplikasi penumpang"
  # Penumpang memesan dari ponselnya lewat API mobile (`POST /api/v1/orders`) — persis
  # yang dilakukan aplikasi penumpang. Staf tidak membuat permintaan ini.
  local body
  body="$(jq -nc --arg pm "$payment" \
    --argjson plat "$PICKUP_LAT" --argjson plng "$PICKUP_LNG" \
    --argjson dlat "$DROP_LAT" --argjson dlng "$DROP_LNG" \
    '{service_type:"ojek",payment_method:$pm,
      pickup:{address:"RS Agung, Mataram (aplikasi penumpang)",lat:$plat,lng:$plng},
      drop:{address:"Bandara Lama, Mataram (aplikasi penumpang)",lat:$dlat,lng:$dlng}}')"

  # Kalau penumpang sudah punya permintaan yang menunggu, staf memakai permintaan itu —
  # inilah situasi yang paling sering terjadi di lapangan (permintaan sudah masuk sebelum
  # halaman simulasi dibuka). Kalau belum ada, penumpang memesan sekarang dari aplikasinya.
  RESPONSE="$(curl -sS "$BASE_URL/api/v1/orders?limit=10" \
    -H "Authorization: Bearer $CUSTOMER_TOKEN" -w $'\n%{http_code}')"
  STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
  BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
  expect_status "daftar order penumpang (aplikasi mobile)" 200
  ORDER_ID="$(json '[.data[] | select(.status=="pending" or .status=="searching_driver")][0].id')"

  if [ "$ORDER_ID" != "null" ]; then
    pass "memakai permintaan penumpang yang sudah menunggu: $ORDER_ID"
  else
    RESPONSE="$(curl -sS -X POST "$BASE_URL/api/v1/orders" \
      -H "Authorization: Bearer $CUSTOMER_TOKEN" -H 'content-type: application/json' \
      -H "Idempotency-Key: simulation-check-$(date +%s)-$RANDOM" \
      -d "$body" -w $'\n%{http_code}')"
    STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
    BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
    expect_status "pesan perjalanan dari aplikasi penumpang" 201
    check_eq "status awal permintaan penumpang" "$(json '.data.status')" "pending"
    ORDER_ID="$(json '.data.id')"
    pass "pesanan dibuat dari aplikasi penumpang: $(json '.data.code') ($ORDER_ID)"
  fi

  staff GET /api/v1/admin/simulation/requests?limit=20
  expect_status "daftar permintaan masuk" 200
  check_eq "permintaan penumpang terlihat di halaman simulasi" \
    "$(json --arg id "$ORDER_ID" '[.data[] | select(.id==$id)] | length')" "1"
  pass "kode: $(json --arg id "$ORDER_ID" '[.data[] | select(.id==$id)][0].code')"

  say "$label — staf mengambil permintaan itu (langkah 1 → 2)"
  staff POST "/api/v1/admin/simulation/requests/$ORDER_ID/attach"
  expect_status "ambil permintaan untuk disimulasikan" 200
  check_eq "status order" "$(json '.data.order.status')" "pending"
  check_eq "langkah aktif" "$(json '.data.current_step')" "2"
  pass "permintaan penumpang sekarang dijalankan dari dashboard"

  say "$label — langkah 2: pilih driver, titik awal, lalu ACC"
  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" \
    "$(jq -nc --arg did "$DRIVER_ID" --argjson lat "$DRIVER_START_LAT" --argjson lng "$DRIVER_START_LNG" \
      '{action:"assign_driver",driver_id:$did,position:{lat:$lat,lng:$lng}}')"
  expect_status "ACC + tugaskan driver" 200
  check_eq "status setelah ACC" "$(json '.data.order.status')" "driver_assigned"
  check_eq "leg rute" "$(json '.data.route.leg')" "pickup"
  ROUTE_POINTS="$(json '.data.route.points | length')"
  [ "$ROUTE_POINTS" -ge 2 ] || fail "rute penjemputan tidak punya geometri (points=$ROUTE_POINTS)"
  pass "rute penjemputan siap: $ROUTE_POINTS titik"
  check_coord "rute penjemputan berpangkal dari titik awal driver" \
    "$(json '.data.route.origin.lat')" "$DRIVER_START_LAT"
  check_coord "driver diposisikan di titik awal" \
    "$(json '.data.driver_location.lat')" "$DRIVER_START_LAT"

  # Penjagaan: permintaan yang sudah punya driver tidak boleh diambil staf lain.
  staff POST "/api/v1/admin/simulation/requests/$ORDER_ID/attach"
  expect_status "ambil ulang permintaan yang sudah punya driver" 409
  check_eq "kode error" "$(json '.error.code')" "ORDER_ALREADY_ASSIGNED"  say "$label — langkah 3: driver bergerak menuju titik jemput"
  # Geometri diambil dari state terbaru — sama seperti yang dilakukan peta di browser
  # (muat state → gambar rute → baru bergerak).
  staff GET "/api/v1/admin/simulation/orders/$ORDER_ID"
  expect_status "state simulasi" 200
  MID_POINT="$(json '.data.route.points | .[(length/2|floor)] | "\(.lat) \(.lng)"')"
  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" \
    "$(jq -nc --argjson lat "${MID_POINT%% *}" --argjson lng "${MID_POINT##* }" '{action:"move",position:{lat:$lat,lng:$lng}}')"
  expect_status "kirim posisi di tengah rute" 200
  check_eq "status otomatis naik ke driver_arriving" "$(json '.data.status')" "driver_arriving"
  check_eq "belum tiba di titik jemput" "$(json '.data.arrived')" "false"

  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" \
    "$(jq -nc --argjson lat "$PICKUP_LAT" --argjson lng "$PICKUP_LNG" '{action:"move",position:{lat:$lat,lng:$lng}}')"
  expect_status "kirim posisi tepat di titik jemput" 200
  check_eq "status otomatis naik ke driver_arrived" "$(json '.data.status')" "driver_arrived"
  check_eq "server menandai tiba" "$(json '.data.arrived')" "true"

  say "$label — langkah 4: konfirmasi penjemputan"
  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" '{"action":"pickup"}'
  expect_status "konfirmasi penjemputan" 200
  check_eq "status" "$(json '.data.order.status')" "trip_started"
  check_eq "leg rute berpindah" "$(json '.data.route.leg')" "trip"
  check_eq "langkah aktif" "$(json '.data.current_step')" "5"

  say "$label — langkah 5: driver bergerak ke titik tujuan"
  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" \
    "$(jq -nc --argjson lat "$DROP_LAT" --argjson lng "$DROP_LNG" '{action:"move",position:{lat:$lat,lng:$lng}}')"
  expect_status "kirim posisi di titik tujuan" 200
  check_eq "status tetap pengantaran berjalan" "$(json '.data.status')" "trip_started"

  say "$label — kanal realtime staf"
  staff POST "/api/v1/admin/orders/$ORDER_ID/channel-ticket"
  expect_status "tiket kanal staf" 200
  check_eq "protokol kanal" "$(json '.data.protocol_version')" "1"
  # `wss://` di produksi, `ws://` saat dijalankan terhadap server dev lokal.
  case "$(json '.data.url')" in
    wss://*/api/v1/orders/*/channel | ws://*/api/v1/orders/*/channel) pass "url kanal: $(json '.data.url')" ;;
    *) fail "url kanal tidak seperti yang diharapkan: $(json '.data.url')" ;;
  esac
  [ "$(json '.data.ticket | length')" -gt 20 ] || fail "tiket kanal kosong/terlalu pendek"
  pass "tiket 60 detik diterbitkan"

  staff GET "/api/v1/admin/orders/$ORDER_ID/channel-stats"
  expect_status "statistik kanal" 200
  check_eq "kanal realtime aktif" "$(json '.data.realtime_active')" "true"
}

# ---------------------------------------------------------------------------
# 3–8. Perjalanan tunai: saldo driver kurang → ditolak, top up → selesai.
# ---------------------------------------------------------------------------
run_trip "cash" "3–8. Perjalanan TUNAI"

say "6/7. Order tunai: biaya layanan ditagih ke saldo driver"
staff GET "/api/v1/admin/simulation/orders/$ORDER_ID"
FEE="$(json '.data.money.platform_fee')"
BALANCE_BEFORE="$(json '.data.money.driver_balance')"
SUFFICIENT_BEFORE="$(json '.data.money.sufficient')"
check_eq "yang akan ditagih ke driver = biaya layanan" "$(json '.data.money.driver_charge')" "$FEE"
check_eq "uang tunai tidak mengkredit driver" "$(json '.data.money.driver_earning')" "0"
pass "saldo driver sebelum top up: Rp$BALANCE_BEFORE (biaya layanan Rp$FEE)"

if [ "$SUFFICIENT_BEFORE" = "false" ]; then
  staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" '{"action":"complete"}'
  # Kesalahan aturan bisnis (bukan bentrok status) dibalas 422.
  expect_status "selesaikan tanpa saldo ditolak" 422
  check_eq "kode error" "$(json '.error.code')" "DRIVER_BALANCE_INSUFFICIENT"
  staff GET "/api/v1/admin/simulation/orders/$ORDER_ID"
  check_eq "order tetap berjalan (tidak setengah selesai)" "$(json '.data.order.status')" "trip_started"
  pass "driver diminta top up dulu"
else
  pass "saldo driver sudah cukup dari jalannya sebelumnya — penolakan tidak diuji ulang"
fi

say "6/7. Top up driver lalu selesaikan order tunai"
staff POST /api/v1/admin/simulation/topup \
  "$(jq -nc --arg id "$DRIVER_ID" --argjson amount "$TOPUP_DRIVER" '{target:"driver",id:$id,amount:$amount}')"
expect_status "top up driver" 200
check_eq "saldo driver bertambah tepat sebesar top up" \
  "$(json '.data.balance')" "$((BALANCE_BEFORE + TOPUP_DRIVER))"

staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" '{"action":"complete"}'
expect_status "selesaikan perjalanan tunai" 200
check_eq "status akhir" "$(json '.data.state.order.status')" "completed"
check_eq "uang tunai tidak mengkredit driver" "$(json '.data.state.money.driver_earning')" "0"
check_eq "biaya layanan ditagih ke driver" "$(json '.data.state.money.driver_charge')" "$FEE"
check_eq "saldo driver setelah perjalanan" \
  "$(json '.data.state.money.driver_balance')" "$((BALANCE_BEFORE + TOPUP_DRIVER - FEE))"
check_eq "angka uang sudah dibukukan" "$(json '.data.state.money.settlement_state')" "settled"
check_eq "metode bayar order" "$(json '.data.state.order.payment_method')" "cash"

# Daftar pembayaran hanya terbaca role dengan `payment:read` (bukan ops).
admin_request GET "/api/v1/admin/payments?limit=20"
expect_status "daftar pembayaran" 200
check_eq "baris pembayaran order tunai ini paid" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.order_id==$id)][0].status')" "paid"

# ---------------------------------------------------------------------------
# 9–11. Perjalanan ConnectPay: saldo penumpang terpotong, driver menerima sisanya.
# ---------------------------------------------------------------------------
say "9. Top up penumpang supaya bisa bayar ConnectPay"
# Penting: saldo dicek saat order dibuat (`assertSufficientBalance`), jadi pengisian
# saldo harus dilakukan sebelum permintaan ConnectPay dibuat.
staff GET /api/v1/admin/simulation/options
CUSTOMER_BALANCE_BEFORE="$(json --arg id "$CUSTOMER_ID" '[.data.customers[] | select(.id==$id)][0].balance')"

staff POST /api/v1/admin/simulation/topup \
  "$(jq -nc --arg id "$CUSTOMER_ID" --argjson amount "$TOPUP_CUSTOMER" '{target:"customer",id:$id,amount:$amount}')"
expect_status "top up penumpang" 200
CUSTOMER_BALANCE_TOPUP="$(json '.data.balance')"
check_eq "saldo penumpang setelah top up" "$CUSTOMER_BALANCE_TOPUP" "$((CUSTOMER_BALANCE_BEFORE + TOPUP_CUSTOMER))"

run_trip "connectpay" "9. Perjalanan CONNECTPAY"

staff GET "/api/v1/admin/simulation/orders/$ORDER_ID"
TOTAL="$(json '.data.money.paid_amount')"
FEE="$(json '.data.money.platform_fee')"
DRIVER_BALANCE_BEFORE="$(json '.data.money.driver_balance')"
check_eq "pratinjau: saldo driver cukup" "$(json '.data.money.sufficient')" "true"

say "9. Selesaikan order ConnectPay"
staff POST "/api/v1/admin/simulation/orders/$ORDER_ID/actions" '{"action":"complete"}'
expect_status "selesaikan perjalanan ConnectPay" 200
check_eq "status akhir" "$(json '.data.state.order.status')" "completed"
check_eq "penumpang terpotong sebesar total" "$(json '.data.state.money.customer_balance')" "$((CUSTOMER_BALANCE_TOPUP - TOTAL))"
check_eq "driver menerima total dikurangi biaya layanan" \
  "$(json '.data.state.money.driver_earning')" "$((TOTAL - FEE))"
check_eq "saldo driver bertambah" \
  "$(json '.data.state.money.driver_balance')" "$((DRIVER_BALANCE_BEFORE + TOTAL - FEE))"
pass "total Rp$TOTAL · biaya layanan Rp$FEE · diterima driver Rp$((TOTAL - FEE))"

admin_request GET "/api/v1/admin/payments?limit=20"
expect_status "daftar pembayaran" 200
check_eq "baris pembayaran ConnectPay paid" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.order_id==$id)][0].status')" "paid"

say "11. Jejak audit & ledger driver"
admin_request GET "/api/v1/admin/audit-logs?limit=50"
expect_status "audit log" 200
check_eq "audit pengambilan permintaan mobile" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.entity_id==$id and .action=="order.simulate_attach")] | length >= 1')" "true"
check_eq "audit penjemputan" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.entity_id==$id and .action=="order.simulate_pickup")] | length >= 1')" "true"
check_eq "audit penyelesaian" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.entity_id==$id and .action=="order.simulate_complete")] | length >= 1')" "true"
check_eq "audit top up driver" \
  "$(json --arg id "$DRIVER_ID" '[.data[] | select(.entity_id==$id and .action=="driver.wallet_topup")] | length >= 1')" "true"
check_eq "audit top up penumpang" \
  "$(json --arg id "$CUSTOMER_ID" '[.data[] | select(.entity_id==$id and .action=="customer.wallet_topup")] | length >= 1')" "true"

staff GET "/api/v1/admin/simulation/orders/$ORDER_ID"
expect_status "state simulasi" 200
LAST_REASON="$(json '.data.driver_ledger[0].reason')"
check_eq "mutasi ledger terakhir driver" "$LAST_REASON" "trip_earning"
check_eq "saldo ledger cocok dengan saldo terkini" \
  "$(json '.data.driver_ledger[0].balance_after')" "$(json '.data.money.driver_balance')"

say "12. Permintaan manual (cadangan tanpa aplikasi penumpang) tetap bisa"
staff POST /api/v1/admin/simulation/orders \
  "$(jq -nc --arg cid "$CUSTOMER_ID" '{customer_id:$cid,service_type:"ojek",payment_method:"cash",pickup:{address:"Cadangan manual: titik jemput",lat:-8.593581,lng:116.154842},drop:{address:"Cadangan manual: titik tujuan",lat:-8.597485,lng:116.216812}}')"
expect_status "buat permintaan manual" 201
MANUAL_ID="$(json '.data.order.id')"
staff POST "/api/v1/admin/simulation/orders/$MANUAL_ID/actions" \
  '{"action":"cancel","reason":"uji: permintaan manual dibatalkan"}'
expect_status "batalkan permintaan manual" 200
check_eq "status" "$(json '.data.order.status')" "cancelled"

admin_request GET "/api/v1/admin/audit-logs?limit=50"
check_eq "audit permintaan manual" \
  "$(json --arg id "$MANUAL_ID" '[.data[] | select(.entity_id==$id and .action=="order.simulate_create")] | length >= 1')" "true"

say "13. Halaman /simulasi tidak masuk sidebar"
SIDEBAR_HTML="$(curl -sS -b "$COOKIE_JAR" "$BASE_URL/dashboard")"
if printf '%s' "$SIDEBAR_HTML" | grep -q 'href="/simulasi"'; then
  fail "halaman /simulasi muncul di sidebar dashboard"
fi
pass "sidebar dashboard bersih, halaman tetap bisa dibuka langsung"

PAGE_STATUS="$(curl -sS -b "$COOKIE_JAR" -o /tmp/connect-check-simulation.html -w '%{http_code}' "$BASE_URL/simulasi")"
check_eq "halaman /simulasi (sesi staf)" "$PAGE_STATUS" "200"

if grep -qE '^https?://(localhost|127\.0\.0\.1)' <<< "$BASE_URL"; then
  # Astro dev tidak mengirim badan HTML untuk halaman dashboard (perilaku dev, bukan
  # perilaku worker), jadi isi halaman hanya diperiksa saat dijalankan ke produksi.
  pass "isi halaman dilewati di mode dev lokal"
else
  grep -q "Simulasi perjalanan" /tmp/connect-check-simulation.html \
    && pass "halaman merender judulnya" \
    || fail "halaman /simulasi tidak merender isi"
fi
rm -f /tmp/connect-check-simulation.html

NO_SESSION_STATUS="$(curl -sS -o /dev/null -w '%{http_code}' "$BASE_URL/simulasi")"
check_eq "halaman /simulasi tanpa sesi dialihkan" "$NO_SESSION_STATUS" "302"

printf '\n\033[32m%s\033[0m\n' "SEMUA PEMERIKSAAN LOLOS"
