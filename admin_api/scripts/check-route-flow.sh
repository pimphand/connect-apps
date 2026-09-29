#!/usr/bin/env bash
#
# Verifikasi end-to-end flow rute & tracking (lihat docs/route_tracking_flow.md).
#
# Empat langkah flow yang diuji:
#   1. driver melihat rute penumpang sebelum ACC      → GET  /orders/{id}/route?leg=trip
#   2. setelah ACC driver mengirim rute realtime      → POST /orders/{id}/accept + /driver/location
#   3. tombol "sudah sampai" mengubah status ke       → POST /orders/{id}/pickup-complete
#      pengantaran (trip_started)
#   4. peta driver & penumpang menuju titik akhir     → GET  /orders/{id}/track (leg=trip)
#   5. ikon motor mengikuti titik rute realtime       → track.progress (snapped/bearing/eta)
#
# Pemakaian:
#   BASE_URL=https://connect-admin.faisaldwiki69.workers.dev scripts/check-route-flow.sh
#
# Exit code 0 = semua pemeriksaan lolos. Script membuat satu order percobaan dan
# menyelesaikannya di akhir; kalau berhenti di tengah, selesaikan order itu dulu
# sebelum menjalankannya lagi.

set -euo pipefail

BASE_URL="${BASE_URL:-https://connect-admin.faisaldwiki69.workers.dev}"
CUSTOMER_EMAIL="${CUSTOMER_EMAIL:-ayu@example.com}"
CUSTOMER_PASSWORD="${CUSTOMER_PASSWORD:-Connect#2026}"
OTHER_CUSTOMER_EMAIL="${OTHER_CUSTOMER_EMAIL:-dimas@example.com}"
DRIVER_PHONE="${DRIVER_PHONE:-081298765401}"
DRIVER_PASSWORD="${DRIVER_PASSWORD:-Connect#2026}"

# Sekitar Mataram (Lombok) — sama dengan contoh koordinat di dokumen flow.
PICKUP_LAT="${PICKUP_LAT:--8.593581}"
PICKUP_LNG="${PICKUP_LNG:-116.154842}"
DROP_LAT="${DROP_LAT:--8.597485}"
DROP_LNG="${DROP_LNG:-116.216812}"

# Driver mulai ~1,5 km dari titik jemput supaya rute penjemputan punya panjang nyata.
START_LAT="$(jq -n --argjson lat "$PICKUP_LAT" --argjson lng "$PICKUP_LNG" '$lat - 0.01')"
START_LNG="$(jq -n --argjson lat "$PICKUP_LAT" --argjson lng "$PICKUP_LNG" '$lng - 0.01')"

RESPONSE=""
STATUS=""
BODY=""

say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*" >&2; exit 1; }
check_eq() { [ "$2" = "$3" ] && pass "$1 = $2" || fail "$1: harap [$3], dapat [$2]"; }
check_true() { [ "$2" = "true" ] && pass "$1" || fail "$1"; }
check_close() {
  local ok
  ok="$(jq -n --argjson a "$2" --argjson b "$3" '($a - $b) < 0.000001 and ($b - $a) < 0.000001')"
  check_true "$1 (dapat $2, harap $3)" "$ok"
}

request() {
  local method=$1 path=$2 token=$3 body=${4-}
  local args=(-sS -X "$method" "$BASE_URL$path" -w $'\n%{http_code}')
  [ -n "$token" ] && args+=(-H "Authorization: Bearer $token")
  [ -n "$body" ] && args+=(-H 'content-type: application/json' -d "$body")

  RESPONSE="$(curl "${args[@]}")"
  STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
  BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
}

expect_status() { check_eq "$1" "$STATUS" "$2"; }

json() { printf '%s' "$BODY" | jq -r "$@"; }

say "1. Login penumpang & driver"
request POST /api/v1/auth/login "" "$(jq -nc --arg e "$CUSTOMER_EMAIL" --arg p "$CUSTOMER_PASSWORD" '{email:$e,password:$p}')"
expect_status "login penumpang" 200
CUSTOMER_TOKEN="$(json '.data.access_token')"
[ "${#CUSTOMER_TOKEN}" -gt 20 ] || fail "token penumpang tidak diterima"
pass "token penumpang diterima"

request POST /api/v1/auth/login "" "$(jq -nc --arg e "$OTHER_CUSTOMER_EMAIL" --arg p "$CUSTOMER_PASSWORD" '{email:$e,password:$p}')"
expect_status "login penumpang lain" 200
OTHER_CUSTOMER_TOKEN="$(json '.data.access_token')"

request POST /api/v1/driver/auth/login "" "$(jq -nc --arg p "$DRIVER_PHONE" --arg s "$DRIVER_PASSWORD" '{phone:$p,password:$s}')"
expect_status "login driver" 200
DRIVER_TOKEN="$(json '.data.access_token')"
[ "${#DRIVER_TOKEN}" -gt 20 ] || fail "token driver tidak diterima"
pass "token driver diterima"

say "2. Siapkan order motor untuk diuji"
ORDER_BODY="$(jq -nc \
  --argjson plat "$PICKUP_LAT" --argjson plng "$PICKUP_LNG" \
  --argjson dlat "$DROP_LAT" --argjson dlng "$DROP_LNG" \
  '{service_type:"motor",payment_method:"cash",
    pickup:{address:"Titik jemput uji rute",lat:$plat,lng:$plng},
    drop:{address:"Tujuan uji rute",lat:$dlat,lng:$dlng}}')"

RESPONSE="$(curl -sS -X POST "$BASE_URL/api/v1/orders" \
  -H "Authorization: Bearer $CUSTOMER_TOKEN" -H 'content-type: application/json' \
  -H "Idempotency-Key: route-check-$(date +%s)-$RANDOM" \
  -d "$ORDER_BODY" -w $'\n%{http_code}')"
STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
BODY="$(printf '%s' "$RESPONSE" | sed '$d')"

if [ "$STATUS" = "409" ]; then
  say "Order aktif sudah ada — memakai order yang sedang berjalan"
  request GET "/api/v1/orders?limit=10" "$CUSTOMER_TOKEN"
  expect_status "daftar order penumpang" 200
  ORDER_ID="$(json '[.data[] | select(.status=="pending" or .status=="searching_driver")][0].id')"
  [ "$ORDER_ID" != "null" ] || fail "tidak ada order pending; selesaikan order aktif lalu ulangi"
  pass "memakai order $ORDER_ID"
else
  expect_status "buat order" 201
  ORDER_ID="$(json '.data.id')"
  pass "order dibuat: $ORDER_ID (status $(json '.data.status'))"
fi

say "3. Driver online di titik awal + melihat order masuk"
request POST /api/v1/driver/availability "$DRIVER_TOKEN" "$(jq -nc --argjson lat "$START_LAT" --argjson lng "$START_LNG" '{is_online:true,lat:$lat,lng:$lng}')"
expect_status "set driver online" 200
request POST /api/v1/driver/location "$DRIVER_TOKEN" "$(jq -nc --argjson lat "$START_LAT" --argjson lng "$START_LNG" '{lat:$lat,lng:$lng}')"
expect_status "kirim lokasi driver" 204

request GET "/api/v1/driver/orders/available?lat=$START_LAT&lng=$START_LNG&radius_meters=20000&limit=50" "$DRIVER_TOKEN"
expect_status "daftar order tersedia" 200
FOUND="$(json --arg id "$ORDER_ID" '[.data[] | select(.id==$id)] | length')"
check_eq "order uji muncul di daftar tawaran" "$FOUND" "1"

say "4. LANGKAH 1 — driver melihat rute penumpang sebelum ACC (leg=trip)"
request GET "/api/v1/orders/$ORDER_ID/route?leg=trip" "$DRIVER_TOKEN"
expect_status "rute penumpang" 200
check_eq "leg" "$(json '.data.route.leg')" "trip"
check_eq "geometri LineString" "$(json '.data.route.geometry.type')" "LineString"
POINT_COUNT="$(json '.data.route.points | length')"
[ "$POINT_COUNT" -ge 2 ] || fail "rute penumpang hanya $POINT_COUNT titik"
pass "penyedia=$(json '.data.route.provider') titik=$POINT_COUNT jarak=$(json '.data.route.distance_meters')m durasi=$(json '.data.route.duration_seconds')s"
check_close "titik akhir rute = tujuan order" "$(json '.data.route.destination.lng')" "$DROP_LNG"

say "5. LANGKAH 2 — ACC order, lalu rute realtime dari titik awal driver"
request POST "/api/v1/orders/$ORDER_ID/accept" "$DRIVER_TOKEN"
expect_status "ACC order" 200
check_eq "status setelah ACC" "$(json '.data.status')" "driver_assigned"

request GET "/api/v1/orders/$ORDER_ID/route" "$DRIVER_TOKEN"
expect_status "rute aktif driver" 200
check_eq "leg otomatis saat penjemputan" "$(json '.data.route.leg')" "pickup"
check_close "titik awal = posisi driver saat ACC" "$(json '.data.route.origin.lat')" "$START_LAT"
check_close "titik akhir = titik jemput" "$(json '.data.route.destination.lat')" "$PICKUP_LAT"
check_close "titik akhir (lng)" "$(json '.data.route.destination.lng')" "$PICKUP_LNG"
TRAVELED="$(json '.data.progress.traveled_meters')"
[ "$TRAVELED" -le 500 ] || fail "progres awal harus dekat titik awal, dapat ${TRAVELED}m"
pass "progres awal ${TRAVELED}m, arah $(json '.data.progress.bearing_degrees')°, ETA $(json '.data.progress.eta_seconds')s"

say "5b. Geometri rute dibekukan (tidak dihitung ulang saat driver bergerak)"
COMPUTED_AT="$(json '.data.route.computed_at')"
NEAR_LAT="$(jq -n --argjson lat "$START_LAT" '$lat + 0.003')"
NEAR_LNG="$(jq -n --argjson lng "$START_LNG" '$lng + 0.003')"
request POST /api/v1/driver/location "$DRIVER_TOKEN" "$(jq -nc --argjson lat "$NEAR_LAT" --argjson lng "$NEAR_LNG" '{lat:$lat,lng:$lng}')"
expect_status "geser posisi driver" 204
request GET "/api/v1/orders/$ORDER_ID/route" "$DRIVER_TOKEN"
expect_status "rute setelah bergerak" 200
check_eq "geometri lama dipakai ulang" "$(json '.data.route.computed_at')" "$COMPUTED_AT"
check_eq "rute tetap bertanda cache" "$(json '.data.route.cached')" "true"
TRAVELED2="$(json '.data.progress.traveled_meters')"
[ "$TRAVELED2" -gt "$TRAVELED" ] || fail "progres harus bertambah setelah driver maju (${TRAVELED}m → ${TRAVELED2}m)"
pass "progres bertambah ${TRAVELED}m → ${TRAVELED2}m"

say "6. Peta penumpang menerima rute + posisi motor yang sama"
request GET "/api/v1/orders/$ORDER_ID/track" "$CUSTOMER_TOKEN"
expect_status "snapshot track penumpang" 200
check_eq "leg penumpang saat penjemputan" "$(json '.data.route.leg')" "pickup"
check_eq "geometri ikut dikirim" "$(json '.data.route.geometry.type')" "LineString"
check_eq "ikon motor menempel di rute" "$(json '.data.progress.snapped.lat != null')" "true"
check_eq "kanal realtime disertakan" "$(json '.data.channel.protocol_version != null')" "true"
check_eq "driver terlihat penumpang" "$(json '.data.driver.id != null')" "true"
check_eq "rute penumpang = rute driver" "$(json '.data.route.computed_at')" "$COMPUTED_AT"

request GET "/api/v1/orders/$ORDER_ID/track?include_route=false" "$CUSTOMER_TOKEN"
expect_status "snapshot lanjutan tanpa geometri" 200
check_eq "geometri tidak dikirim ulang" "$(json '.data.route.points')" "null"
check_eq "progres tetap dikirim" "$(json '.data.progress.snapped.lat != null')" "true"

say "7. LANGKAH 3 — tombol \"sudah sampai\" → pengantaran (trip_started)"
request POST "/api/v1/orders/$ORDER_ID/pickup-complete" "$DRIVER_TOKEN"
expect_status "tombol sudah sampai" 200
check_eq "status" "$(json '.data.status')" "trip_started"
# Perjalanan yang sedang berjalan boleh ditutup driver, atau dihentikan **staf**
# (pembatalan staf di tengah perjalanan — lihat TRANSITIONS.trip_started).
check_eq "status berikutnya" "$(json '.data.allowed_next_statuses | join(",")')" "completed,cancelled"
TRANSITIONS="$(json '[.data.timeline[].to_status] | join(",")')"
case "$TRANSITIONS" in
  *driver_arriving*driver_arrived*trip_started*) pass "urutan transisi utuh: $TRANSITIONS" ;;
  *) fail "urutan transisi tidak sesuai: $TRANSITIONS" ;;
esac

request POST "/api/v1/orders/$ORDER_ID/pickup-complete" "$DRIVER_TOKEN"
expect_status "panggilan ulang idempoten" 200
check_eq "status tetap" "$(json '.data.status')" "trip_started"

say "8. LANGKAH 4 — peta driver & penumpang menuju titik akhir (leg=trip)"
request GET "/api/v1/orders/$ORDER_ID/track" "$CUSTOMER_TOKEN"
expect_status "track penumpang saat pengantaran" 200
check_eq "leg penumpang saat pengantaran" "$(json '.data.route.leg')" "trip"
check_close "tujuan = titik akhir order" "$(json '.data.route.destination.lng')" "$DROP_LNG"
TRIP_COMPUTED_AT="$(json '.data.route.computed_at')"

request GET "/api/v1/orders/$ORDER_ID/route" "$DRIVER_TOKEN"
expect_status "rute driver saat pengantaran" 200
check_eq "leg driver saat pengantaran" "$(json '.data.route.leg')" "trip"
check_eq "driver & penumpang memakai geometri yang sama" "$(json '.data.route.computed_at')" "$TRIP_COMPUTED_AT"

say "9. Ikon motor bergerak mengikuti titik rute"
MID_LAT="$(jq -n --argjson a "$PICKUP_LAT" --argjson b "$DROP_LAT" '$a + ($b - $a) * 0.5')"
MID_LNG="$(jq -n --argjson a "$PICKUP_LNG" --argjson b "$DROP_LNG" '$a + ($b - $a) * 0.5')"
request POST /api/v1/driver/location "$DRIVER_TOKEN" "$(jq -nc --argjson lat "$MID_LAT" --argjson lng "$MID_LNG" '{lat:$lat,lng:$lng}')"
expect_status "driver setengah jalan" 204

request GET "/api/v1/orders/$ORDER_ID/track" "$CUSTOMER_TOKEN"
expect_status "track setelah driver bergerak" 200
RATIO="$(json '.data.progress.ratio')"
RATIO_OK="$(jq -n --argjson r "$RATIO" '$r > 0.2 and $r < 0.9')"
check_true "progres di tengah rute (ratio=$RATIO)" "$RATIO_OK"
check_true "posisi motor ditempelkan ke garis + arah + ETA" \
  "$(json '.data.progress.snapped.lat != null and .data.progress.bearing_degrees != null and .data.progress.eta_seconds > 0')"
REMAINING="$(json '.data.progress.remaining_meters')"
TOTAL="$(json '.data.route.distance_meters')"
[ "$REMAINING" -lt "$TOTAL" ] || fail "sisa jarak ($REMAINING) harus lebih kecil dari total ($TOTAL)"
pass "sisa ${REMAINING}m dari ${TOTAL}m, ETA $(json '.data.progress.eta_seconds')s"

say "10. Batas akses endpoint rute"
request GET "/api/v1/orders/$ORDER_ID/route" ""
expect_status "tanpa token" 401
request GET "/api/v1/orders/$ORDER_ID/route" "$OTHER_CUSTOMER_TOKEN"
expect_status "penumpang lain" 404
request GET "/api/v1/orders/$ORDER_ID/route?leg=pickup" "$CUSTOMER_TOKEN"
expect_status "leg=pickup oleh penumpang" 200

say "11. Selesaikan order uji"
request POST "/api/v1/orders/$ORDER_ID/complete" "$DRIVER_TOKEN"
expect_status "selesaikan order" 200
check_eq "status akhir" "$(json '.data.status')" "completed"
request POST "/api/v1/orders/$ORDER_ID/pickup-complete" "$DRIVER_TOKEN"
expect_status "sudah sampai setelah selesai (ditolak)" 409
check_eq "kode error" "$(json '.error.code')" "ORDER_INVALID_STATUS"

printf '\n\033[32mSemua pemeriksaan flow rute & tracking lolos.\033[0m\n'
