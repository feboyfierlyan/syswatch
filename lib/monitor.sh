#!/usr/bin/env bash
# Pemantau latar: proses yang terus berjalan walau dashboard ditutup, dan
# mengirim notifikasi sistem saat ada komponen yang bermasalah.
#   syswatch monitor start | stop | status | test | log

SW_HOME=${SYSWATCH_HOME:-$HOME/.syswatch}
MON_PID_FILE=$SW_HOME/monitor.pid
MON_LOG=$SW_HOME/alerts.log
MON_INTERVAL=${SYSWATCH_INTERVAL:-5}          # detik antar-pengecekan
MON_COOLDOWN=${SYSWATCH_COOLDOWN:-900}        # jeda sebelum peringatan yang sama diulang
MON_CPU_MAX=${SYSWATCH_CPU_MAX:-90}
MON_MEM_MAX=${SYSWATCH_MEM_MAX:-90}
MON_DISK_MAX=${SYSWATCH_DISK_MAX:-92}
MON_TEMP_MAX=${SYSWATCH_TEMP_MAX:-85}
MON_BAT_MIN=${SYSWATCH_BAT_MIN:-15}

# mon_pid -> RET berisi PID kalau pemantau sedang jalan
mon_pid() {
  local p=''
  RET=''
  [[ -r $MON_PID_FILE ]] && read -r p < "$MON_PID_FILE"
  [[ -n $p && $p != *[!0-9]* ]] || return 1
  kill -0 "$p" 2>/dev/null || return 1
  RET=$p
}

# mon_notifier -> RET: cara notifikasi yang tersedia di sistem ini
mon_notifier() {
  if [[ $(uname -s 2>/dev/null) == Darwin ]] && command -v osascript >/dev/null 2>&1; then RET=macos
  elif grep -qi microsoft /proc/version 2>/dev/null && command -v powershell.exe >/dev/null 2>&1; then RET=wsl
  elif command -v notify-send >/dev/null 2>&1; then RET=linux
  else RET=log; fi
}

# mon_notify judul pesan: kirim pop-up (kalau bisa) dan selalu catat ke log
mon_notify() {
  local title=$1 msg=$2 t m
  mkdir -p "$SW_HOME" 2>/dev/null
  printf '%s  %s: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$title" "$msg" >> "$MON_LOG"
  mon_notifier
  case $RET in
    macos)
      t=${title//\\/}; t=${t//\"/}; m=${msg//\\/}; m=${m//\"/}
      osascript -e "display notification \"$m\" with title \"Syswatch\" subtitle \"$t\" sound name \"Basso\"" >/dev/null 2>&1 ;;
    linux)
      notify-send -u critical -a Syswatch "Syswatch: $title" "$msg" >/dev/null 2>&1 ;;
    wsl)
      t=${title//\'/}; m=${msg//\'/}
      powershell.exe -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; \$n = New-Object System.Windows.Forms.NotifyIcon; \$n.Icon = [System.Drawing.SystemIcons]::Warning; \$n.Visible = \$true; \$n.ShowBalloonTip(8000, 'Syswatch: $t', '$m', [System.Windows.Forms.ToolTipIcon]::Warning); Start-Sleep -Seconds 9; \$n.Dispose()" >/dev/null 2>&1 & ;;
  esac
  return 0
}

# mon_alert kunci judul pesan: kirim, kecuali peringatan yang sama masih dalam masa jeda
mon_alert() {
  local key=$1 last
  eval "last=\${MON_LAST_$key:-}"
  if [[ -n $last ]] && (( SECONDS - last < MON_COOLDOWN )); then return; fi
  eval "MON_LAST_$key=\$SECONDS"
  mon_notify "$2" "$3"
}

mon_check() {
  local line n rest p worst=0 wm=''
  # CPU dan suhu harus tinggi beberapa kali berturut-turut, supaya lonjakan sesaat tidak dihitung
  if (( S_CPU >= MON_CPU_MAX )); then MON_N_CPU=$(( MON_N_CPU + 1 )); else MON_N_CPU=0; fi
  (( MON_N_CPU >= 6 )) && mon_alert cpu 'CPU bekerja berat' "CPU $S_CPU% terus-menerus. Tutup aplikasi yang berat."
  if (( S_MEM >= MON_MEM_MAX )); then MON_N_MEM=$(( MON_N_MEM + 1 )); else MON_N_MEM=0; fi
  (( MON_N_MEM >= 2 )) && mon_alert mem 'Memori hampir penuh' "Memori terpakai $S_MEM%. Tutup aplikasi atau tab browser yang tidak dipakai."
  while IFS='|' read -r line n rest p; do
    [[ -z $line || -z $p ]] && continue
    (( p > worst )) && { worst=$p; wm=$line; }
  done <<< "$S_DISKS"
  (( worst >= MON_DISK_MAX )) && mon_alert disk 'Penyimpanan hampir penuh' "$wm terpakai $worst%. Hapus file yang tidak terpakai."
  if [[ -n $S_TEMP ]] && (( S_TEMP >= MON_TEMP_MAX )); then MON_N_TEMP=$(( MON_N_TEMP + 1 )); else MON_N_TEMP=0; fi
  (( MON_N_TEMP >= 2 )) && mon_alert temp 'Suhu tinggi' "Suhu $S_TEMP C. Pastikan ventilasi tidak tertutup."
  if (( S_BAT_PRESENT )) && [[ $S_BAT_STATE == discharging ]] && (( S_BAT <= MON_BAT_MIN )); then
    mon_alert bat 'Baterai hampir habis' "Baterai tinggal $S_BAT%. Sambungkan charger."
  fi
  return 0
}

# mon_run: loop pemantau (dipanggil oleh `monitor start` sebagai proses latar)
mon_run() {
  local i=0
  mkdir -p "$SW_HOME" || exit 1
  echo $$ > "$MON_PID_FILE"
  trap 'rm -f "$MON_PID_FILE"; exit 0' INT TERM HUP
  MON_N_CPU=0; MON_N_MEM=0; MON_N_TEMP=0
  sampler_defaults
  if (( DEMO )); then . "$SW_DIR/lib/sampler/demo.sh"
  elif [[ $(uname -s 2>/dev/null) == Darwin ]]; then . "$SW_DIR/lib/sampler/macos.sh"
  else . "$SW_DIR/lib/sampler/linux.sh"; fi
  plat_static; plat_first
  while :; do
    plat_sample "$i"
    mon_check
    sleep "$MON_INTERVAL"
    i=$(( i + 1 ))
  done
}

mon_start() {
  if mon_pid; then echo "Pemantau sudah berjalan (PID $RET)."; return 0; fi
  mkdir -p "$SW_HOME" || { echo "syswatch: gagal membuat $SW_HOME" >&2; return 1; }
  nohup "$SW_SRC" monitor run < /dev/null > /dev/null 2>&1 &
  sleep 1
  if mon_pid; then
    echo "Pemantau berjalan di latar (PID $RET), cek tiap $MON_INTERVAL detik."
    mon_notifier
    if [[ $RET == log ]]; then echo "Notifikasi pop-up tidak tersedia di sistem ini; peringatan hanya dicatat di $MON_LOG"
    else echo "Peringatan muncul sebagai notifikasi dan dicatat di $MON_LOG"; fi
  else echo 'syswatch: pemantau gagal dijalankan' >&2; return 1; fi
}

mon_stop() {
  if mon_pid; then kill "$RET" 2>/dev/null; rm -f "$MON_PID_FILE"; echo "Pemantau dihentikan (PID $RET)."
  else echo 'Pemantau tidak sedang berjalan.'; fi
}

mon_status() {
  if mon_pid; then echo "Pemantau: berjalan (PID $RET)"; else echo 'Pemantau: mati'; fi
  mon_notifier
  case $RET in
    macos) echo 'Notifikasi: Notification Center macOS' ;; linux) echo 'Notifikasi: notify-send' ;;
    wsl) echo 'Notifikasi: balon Windows lewat PowerShell' ;; *) echo 'Notifikasi: tidak tersedia, hanya log' ;;
  esac
  echo "Batas: CPU $MON_CPU_MAX% · memori $MON_MEM_MAX% · disk $MON_DISK_MAX% · suhu $MON_TEMP_MAX C · baterai $MON_BAT_MIN%"
  if [[ -s $MON_LOG ]]; then echo 'Peringatan terakhir:'; tail -n 5 "$MON_LOG"
  else echo 'Belum ada peringatan.'; fi
}

mon_main() {
  case ${1:-} in
    start) mon_start ;;
    stop) mon_stop ;;
    status|'') mon_status ;;
    run) mon_run ;;
    test) mon_notify 'Uji notifikasi' 'Kalau pesan ini muncul, notifikasi Syswatch berfungsi.'
          mon_notifier; if [[ $RET == log ]]; then echo "Pop-up tidak tersedia; pesan uji dicatat di $MON_LOG"; else echo 'Notifikasi uji dikirim.'; fi ;;
    log) if [[ -s $MON_LOG ]]; then cat "$MON_LOG"; else echo 'Belum ada peringatan.'; fi ;;
    *) echo 'Pemakaian: syswatch monitor start|stop|status|test|log' >&2; return 2 ;;
  esac
}
