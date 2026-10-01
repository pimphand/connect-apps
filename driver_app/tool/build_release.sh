#!/usr/bin/env bash
#
# Membangun rilis aplikasi driver.
#
# Jangan memakai `flutter build apk` polos sebagai patokan ukuran. Itu build debug, dan hasilnya
# 132 MB karena membawa seluruh kernel Dart untuk JIT plus lapisan validasi Vulkan — keduanya
# tidak ada di rilis. Rilis dikompilasi AOT dan hanya memuat satu ABI per berkas: 19–24 MB.
#
# Dua keluaran, untuk dua keperluan:
#   * appbundle (.aab) — diunggah ke Play Store; Play mengirim hanya bagian yang dibutuhkan
#     tiap perangkat, jadi unduhannya lebih kecil daripada APK di bawah.
#   * APK per-ABI — untuk dibagikan langsung (uji internal, sideload). `--split-per-abi`
#     mencegah satu berkas memuat arsitektur yang tidak dipakai perangkatnya.
#
set -euo pipefail

cd "$(dirname "$0")/.."

FLUTTER="${FLUTTER:-flutter}"

echo "==> AAB untuk Play Store"
"$FLUTTER" build appbundle --release

echo "==> APK per-ABI untuk dibagikan langsung"
"$FLUTTER" build apk --release --split-per-abi

echo
echo "==> Hasil"
ls -lh build/app/outputs/bundle/release/*.aab build/app/outputs/flutter-apk/*release*.apk
