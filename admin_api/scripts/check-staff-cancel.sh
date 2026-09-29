#!/usr/bin/env bash
#
# Verifikasi end-to-end pembatalan order oleh staf (lihat admin_api/PROGRESS.md).
#
# Yang diuji:
#   1. driver mendorong order sampai `trip_started`
#   2. kontrak DTO: can_cancel=false, can_cancel_staff=true            → GET /orders/{id}
#   3. penumpang tetap TIDAK bisa membatalkan perjalanan berjalan       → 409
#   4. filter dashboard dengan field kosong tidak lagi error            → GET /dashboard/orders?…
#   5. staf membatalkan order `trip_started` dari API dashboard         → cancelled
#   6. jejaknya lengkap: cancel.by/reason, order_events, audit_logs,
#      dan pembayaran `pending` menjadi `failed`
#   7. order yang sudah selesai tetap tidak bisa dibatalkan             → 409
#
# Pemakaian:
#   BASE_URL=https://connect-admin.faisaldwiki69.workers.dev scripts/check-staff-cancel.sh
#
# Exit code 0 = semua pemeriksaan lolos. Script membuat satu order percobaan dan
# membatalkannya di akhir; kalau berhenti di tengah, selesaikan order itu dulu
# sebelum menjalankannya lagi.

set -euo pipefail

BASE_URL="${BASE_URL:-https://connect-admin.faisaldwiki69.workers.dev}"
CUSTOMER_EMAIL="${CUSTOMER_EMAIL:-ayu@example.com}"
CUSTOMER_PASSWORD="${CUSTOMER_PASSWORD:-Connect#2026}"
DRIVER_PHONE="${DRIVER_PHONE:-081298765401}"
DRIVER_PASSWORD="${DRIVER_PASSWORD:-Connect#2026}"
STAFF_EMAIL="${STAFF_EMAIL:-admin@connect.id}"
STAFF_PASSWORD="${STAFF_PASSWORD:-Connect#2026}"

# Sekitar Mataram (Lombok) — sama dengan contoh koordinat di dokumen flow.
PICKUP_LAT="${PICKUP_LAT:--8.593581}"
PICKUP_LNG="${PICKUP_LNG:-116.154842}"
DROP_LAT="${DROP_LAT:--8.597485}"
DROP_LNG="${DROP_LNG:-116.216812}"

REASON="Uji otomatis: penumpang minta dihentikan di tengah jalan"

COOKIE_JAR="$(mktemp -d)/staff.cookies"
trap 'rm -rf "$(dirname "$COOKIE_JAR")"' EXIT

RESPONSE=""
STATUS=""
BODY=""

say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
pass() { printf '  \033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$*" >&2; exit 1; }
check_eq() { [ "$2" = "$3" ] && pass "$1 = $2" || fail "$1: harap [$3], dapat [$2]"; }

request() {
  local method=$1 path=$2 token=$3 body=${4-}
  local args=(-sS -X "$method" "$BASE_URL$path" -w $'\n%{http_code}')
  [ -n "$token" ] && args+=(-H "Authorization: Bearer $token")
  [ -n "$body" ] && args+=(-H 'content-type: application/json' -d "$body")

  RESPONSE="$(curl "${args[@]}")"
  STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
  BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
}

# Endpoint /api/v1/admin/* memakai sesi cookie staf, bukan bearer token.
staff_request() {
  local method=$1 path=$2 body=${3-}
  local args=(-sS -X "$method" "$BASE_URL$path" -b "$COOKIE_JAR" -w $'\n%{http_code}')
  [ -n "$body" ] && args+=(-H 'content-type: application/json' -d "$body")

  RESPONSE="$(curl "${args[@]}")"
  STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
  BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
}

expect_status() { check_eq "$1" "$STATUS" "$2"; }
json() { printf '%s' "$BODY" | jq -r "$@"; }

say "1. Login penumpang, driver, dan staf"
request POST /api/v1/auth/login "" "$(jq -nc --arg e "$CUSTOMER_EMAIL" --arg p "$CUSTOMER_PASSWORD" '{email:$e,password:$p}')"
expect_status "login penumpang" 200
CUSTOMER_TOKEN="$(json '.data.access_token')"

request POST /api/v1/driver/auth/login "" "$(jq -nc --arg p "$DRIVER_PHONE" --arg s "$DRIVER_PASSWORD" '{phone:$p,password:$s}')"
expect_status "login driver" 200
DRIVER_TOKEN="$(json '.data.access_token')"

STATUS="$(curl -sS -c "$COOKIE_JAR" -o /dev/null -w '%{http_code}' \
  -X POST "$BASE_URL/api/auth/login" \
  -H 'content-type: application/x-www-form-urlencoded' \
  --data "email=$(printf '%s' "$STAFF_EMAIL" | jq -sRr @uri)&password=$(printf '%s' "$STAFF_PASSWORD" | jq -sRr @uri)")"
expect_status "login staf (sesi cookie)" 303

say "2. Buat order percobaan"
ORDER_BODY="$(jq -nc \
  --argjson plat "$PICKUP_LAT" --argjson plng "$PICKUP_LNG" \
  --argjson dlat "$DROP_LAT" --argjson dlng "$DROP_LNG" \
  '{service_type:"ojek",pickup:{address:"RS Agung, Mataram",lat:$plat,lng:$plng},
    drop:{address:"Bandara Lama, Mataram",lat:$dlat,lng:$dlng},payment_method:"cash"}')"

RESPONSE="$(curl -sS -X POST "$BASE_URL/api/v1/orders" \
  -H "Authorization: Bearer $CUSTOMER_TOKEN" -H 'content-type: application/json' \
  -H "Idempotency-Key: staff-cancel-check-$(date +%s)-$RANDOM" \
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
  pass "order dibuat: $ORDER_ID"
fi

say "3. Driver mendorong order sampai pengantaran berjalan"
request POST "/api/v1/orders/$ORDER_ID/accept" "$DRIVER_TOKEN"
expect_status "ACC order" 200
check_eq "status setelah ACC" "$(json '.data.status')" "driver_assigned"

request POST "/api/v1/orders/$ORDER_ID/pickup-complete" "$DRIVER_TOKEN"
expect_status "driver sampai + mulai pengantaran" 200
check_eq "status akhir" "$(json '.data.status')" "trip_started"

say "4. Kontrak DTO: perjalanan berjalan hanya bisa dibatalkan staf"
request GET "/api/v1/orders/$ORDER_ID" "$CUSTOMER_TOKEN"
expect_status "detail order (penumpang)" 200
check_eq "can_cancel (penumpang)" "$(json '.data.can_cancel')" "false"
check_eq "can_cancel_staff (staf)" "$(json '.data.can_cancel_staff')" "true"
check_eq "allowed_next_statuses" "$(json '.data.allowed_next_statuses | join(",")')" "completed,cancelled"

say "5. Penumpang tetap tidak boleh membatalkan perjalanan berjalan"
RESPONSE="$(curl -sS -X POST "$BASE_URL/api/v1/orders/$ORDER_ID/cancel" \
  -H "Authorization: Bearer $CUSTOMER_TOKEN" -H 'content-type: application/json' \
  -H "Idempotency-Key: staff-cancel-check-passenger-$(date +%s)-$RANDOM" \
  -d "$(jq -nc --arg r "$REASON" '{reason:$r}')" -w $'\n%{http_code}')"
STATUS="$(printf '%s' "$RESPONSE" | tail -n1)"
BODY="$(printf '%s' "$RESPONSE" | sed '$d')"
expect_status "pembatalan oleh penumpang ditolak" 409
check_eq "kode error" "$(json '.error.code')" "ORDER_INVALID_STATUS"

say "6. Filter dashboard dengan field kosong tidak lagi error"
DASH_URL="$BASE_URL/dashboard/orders?status=searching_driver&service=&payment_method=&from=&to="
DASH_STATUS="$(curl -sS -b "$COOKIE_JAR" -o /tmp/connect-check-staff-cancel.html -w '%{http_code}' "$DASH_URL")"
check_eq "halaman daftar order" "$DASH_STATUS" "200"
if grep -q "Filter yang dikirim tidak valid" /tmp/connect-check-staff-cancel.html; then
  fail "halaman masih membalas 'Filter yang dikirim tidak valid'"
fi
rm -f /tmp/connect-check-staff-cancel.html
pass "filter kosong dianggap 'tidak memfilter'"

say "7. Staf membatalkan order yang sedang berjalan"
staff_request POST "/api/v1/admin/orders/$ORDER_ID/cancel" "$(jq -nc --arg r "$REASON" '{reason:$r}')"
expect_status "pembatalan oleh staf" 200
check_eq "status order" "$(json '.data.status')" "cancelled"
check_eq "alasan tersimpan" "$(json '.data.cancel.reason')" "$REASON"
check_eq "pelaku" "$(json '.data.cancel.by')" "admin"
check_eq "can_cancel_staff setelah dibatalkan" "$(json '.data.can_cancel_staff')" "false"

say "8. Jejak pembatalan lengkap"
request GET "/api/v1/orders/$ORDER_ID/history" "$CUSTOMER_TOKEN"
expect_status "riwayat order (penumpang)" 200
check_eq "status di riwayat" "$(json '.data.status')" "cancelled"
check_eq "event terakhir" "$(json '.data.timeline[-1].to_status')" "cancelled"
check_eq "event terakhir dari status" "$(json '.data.timeline[-1].from_status')" "trip_started"
check_eq "catatan event memuat alasan" \
  "$(json '.data.timeline[-1].note | contains("'"$REASON"'")')" "true"

staff_request GET "/api/v1/admin/audit-logs?action=order.cancel&limit=5"
expect_status "audit log staf" 200
check_eq "audit order ini tercatat" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.entity_id==$id)] | length >= 1')" "true"
check_eq "audit memuat status akhir" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.entity_id==$id)][0].after.status')" "cancelled"

staff_request GET "/api/v1/admin/payments?limit=20"
expect_status "daftar pembayaran" 200
check_eq "pembayaran order ini gagal (tidak ada debit)" \
  "$(json --arg id "$ORDER_ID" '[.data[] | select(.order_id==$id)][0].status')" "failed"

say "9. Order yang sudah selesai tetap tidak bisa dibatalkan"
staff_request GET "/api/v1/admin/orders?status=completed&limit=1"
expect_status "cari order selesai" 200
COMPLETED_ID="$(json '.data[0].id')"
[ "$COMPLETED_ID" != "null" ] || fail "tidak ada order completed untuk diuji"

staff_request POST "/api/v1/admin/orders/$COMPLETED_ID/cancel" "$(jq -nc --arg r "$REASON" '{reason:$r}')"
expect_status "pembatalan order selesai ditolak" 409
check_eq "kode error" "$(json '.error.code')" "ORDER_INVALID_STATUS"

printf '\n\033[32m%s\033[0m\n' "SEMUA PEMERIKSAAN LOLOS"
