#!/usr/bin/env bash
# Uji cepat: cek sintaks semua file dan jalankan mode --once (data asli + demo).
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in syswatch lib/*.sh lib/sampler/*.sh; do
  bash -n "$f" || { echo "GAGAL sintaks: $f"; fail=1; }
done
# bash 3.2 di macOS menganggap byte non-ASCII bagian dari nama variabel:
# "$VAR╭" harus ditulis "${VAR}╭".
if LC_ALL=C grep -n '\$[A-Za-z_][A-Za-z_0-9]*[^ -~]' syswatch lib/*.sh lib/sampler/*.sh | LC_ALL=C grep -v '^[^:]*:[0-9]*:[[:space:]]*#'; then
  echo 'GAGAL: variabel tanpa kurung kurawal diikuti karakter non-ASCII'; fail=1
fi
./syswatch --once > /dev/null || { echo 'GAGAL: --once'; fail=1; }
./syswatch --demo --once | grep -q 'Skor' || { echo 'GAGAL: --demo --once'; fail=1; }
(( fail )) && exit 1
echo 'OK'
