#!/usr/bin/env bash
# Uji cepat: cek sintaks semua file dan jalankan mode --once (data asli + demo).
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in syswatch lib/*.sh lib/sampler/*.sh; do
  bash -n "$f" || { echo "GAGAL sintaks: $f"; fail=1; }
done
./syswatch --once > /dev/null || { echo 'GAGAL: --once'; fail=1; }
./syswatch --demo --once | grep -q 'Skor' || { echo 'GAGAL: --demo --once'; fail=1; }
(( fail )) && exit 1
echo 'OK'
