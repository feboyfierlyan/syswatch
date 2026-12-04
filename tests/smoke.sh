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
h=$(mktemp -d)
SYSWATCH_HOME=$h ./syswatch monitor test > /dev/null && grep -q 'Uji notifikasi' "$h/alerts.log" || { echo 'GAGAL: monitor test'; fail=1; }
SYSWATCH_HOME=$h SYSWATCH_AI_KEY= SYSWATCH_AI_URL= ./syswatch --demo ask hai 2> /dev/null && { echo 'GAGAL: ask tanpa key harus ditolak'; fail=1; }
printf '%s' '{"choices":[{"message":{"content":"a\nb \u00e9"}}]}' | ( . lib/ai.sh; printf '%b' "$(ai_extract)" ) | grep -q 'b é' || { echo 'GAGAL: ai_extract'; fail=1; }
rm -rf "$h"
(( fail )) && exit 1
echo 'OK'
