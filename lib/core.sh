#!/usr/bin/env bash
# Terminal, tema warna, input, dan helper umum.
# Catatan: semua kode harus jalan di bash 3.2 (bawaan macOS).

ESC=$'\033'
R=$'\033[0m'
BOLD=$'\033[1m'
ROWS=24
COLS=80
OUT=''
RET=''
KEY=''
RESIZED=0
TTY_SAVED=''
TERM_ACTIVE=0

# ---------- tema ----------
# Ungu-putih (mengikuti banner) untuk tampilan; hijau/kuning/merah khusus untuk status.
theme_init() {
  local n=${SYSWATCH_COLORS:-}
  if [[ -z $n ]]; then
    case ${TERM:-} in
      *256color*|*kitty*|*alacritty*|*ghostty*|*direct*) n=256 ;;
      *) n=$(tput colors 2>/dev/null || echo 8) ;;
    esac
    [[ -n ${COLORTERM:-} ]] && n=256
  fi
  if (( n >= 256 )); then
    C_W=$'\033[38;5;255m'      # putih
    C_L=$'\033[38;5;183m'      # ungu muda
    C_P=$'\033[38;5;141m'      # ungu
    C_D=$'\033[38;5;97m'       # ungu tua
    C_DIM=$'\033[38;5;103m'    # teks sekunder
    C_BORDER=$'\033[38;5;60m'
    C_TRK=$'\033[38;5;238m'
    C_PINK=$'\033[38;5;213m'
    C_OK=$'\033[38;5;78m'      # hijau: aman
    C_WARN=$'\033[38;5;221m'   # kuning: waspada
    C_RED=$'\033[38;5;203m'    # merah: kritis
    BG_TRK=$'\033[48;5;236m'
    BG_HL=$'\033[48;5;93m'
    GRAD_BRAND=($'\033[38;5;93m' $'\033[38;5;99m' $'\033[38;5;135m' $'\033[38;5;141m' $'\033[38;5;177m' $'\033[38;5;183m')
    GRAD_OK=($'\033[38;5;29m' $'\033[38;5;35m' $'\033[38;5;41m' $'\033[38;5;77m' $'\033[38;5;78m' $'\033[38;5;114m')
    GRAD_WARN=($'\033[38;5;172m' $'\033[38;5;178m' $'\033[38;5;214m' $'\033[38;5;220m' $'\033[38;5;221m' $'\033[38;5;227m')
    GRAD_CRIT=($'\033[38;5;124m' $'\033[38;5;160m' $'\033[38;5;196m' $'\033[38;5;197m' $'\033[38;5;203m' $'\033[38;5;210m')
  else
    C_W=$'\033[97m'; C_L=$'\033[95m'; C_P=$'\033[35m'; C_D=$'\033[35m'
    C_DIM=$'\033[37m'; C_BORDER=$'\033[90m'; C_TRK=$'\033[90m'
    C_PINK=$'\033[95m'; C_OK=$'\033[92m'; C_WARN=$'\033[93m'; C_RED=$'\033[91m'
    BG_TRK=$'\033[100m'; BG_HL=$'\033[45m'
    GRAD_BRAND=("$C_P" "$C_L"); GRAD_OK=($'\033[32m' "$C_OK"); GRAD_WARN=($'\033[33m' "$C_WARN"); GRAD_CRIT=($'\033[31m' "$C_RED")
  fi
}

# status_of nilai ambang_waspada ambang_kritis -> ST (0 aman, 1 waspada, 2 kritis), C_ST
status_of() {
  if (( $1 >= $3 )); then ST=2; C_ST=$C_RED
  elif (( $1 >= $2 )); then ST=1; C_ST=$C_WARN
  else ST=0; C_ST=$C_OK; fi
}

# ---------- terminal ----------
term_size() {
  local s
  s=$(stty size 2>/dev/null)
  if [[ $s == *' '* ]]; then ROWS=${s% *}; COLS=${s#* }; fi
}

term_init() {
  TTY_SAVED=$(stty -g 2>/dev/null)
  if (( COMPAT )); then stty -echo -icanon min 0 time 1 2>/dev/null
  else stty -echo 2>/dev/null; fi
  printf '\033[?1049h\033[?25l\033[?7l\033[2J'
  TERM_ACTIVE=1
  trap 'RESIZED=1' WINCH
  term_size
}

term_restore() {
  (( TERM_ACTIVE )) || return 0
  TERM_ACTIVE=0
  printf '\033[0m\033[?7h\033[?25h\033[?1049l'
  [[ -n $TTY_SAVED ]] && stty "$TTY_SAVED" 2>/dev/null
  return 0
}

# at baris kolom -> tambah perpindahan kursor ke OUT
at() { OUT+="${ESC}[$1;$2H"; }
flush() { printf '%s' "$OUT"; OUT=''; }

# read_key [teks]: tunggu satu frame, isi KEY (up/down/quit/anim/1..9/any/'') dan
# KEY_RAW (karakter mentah). Dengan argumen 1 (mode mengetik), beberapa karakter
# sekaligus ikut diambil supaya ketikan cepat tidak tertinggal.
KEY_RAW=''; KEY_PENDING=''
read_key() {
  local k='' rest='' c i
  if [[ -n $KEY_PENDING ]]; then k=$KEY_PENDING; KEY_PENDING=''
  elif (( COMPAT )); then
    # "x" di akhir menjaga Enter (baris baru) tidak terbuang oleh $(...)
    k=$(dd bs=64 count=1 2>/dev/null; echo x); k=${k%x}
  else
    if IFS= read -rsn1 -t "$FRAME_T" k; then [[ -z $k ]] && k=$'\n'; fi
    if [[ $k == "$ESC" ]]; then
      IFS= read -rsn2 -t 0.02 rest
      k+=$rest
    elif [[ ${1:-0} == 1 && -n $k && $k != $'\n' ]]; then
      for (( i = 0; i < 64; i++ )); do
        IFS= read -rsn1 -t 0.002 c || break
        if [[ -z $c ]]; then KEY_PENDING=$'\n'; break; fi
        if [[ $c == "$ESC" ]]; then IFS= read -rsn2 -t 0.02 rest; KEY_PENDING=$c$rest; break; fi
        k+=$c
      done
    fi
  fi
  KEY_RAW=$k
  case $k in
    '') KEY='' ;;
    "$ESC[A"*|"$ESC"OA*|k|K|w|W) KEY=up ;;
    "$ESC[B"*|"$ESC"OB*|j|J|s|S) KEY=down ;;
    q|Q) KEY=quit ;;
    a|A) KEY=anim ;;
    [1-9]) KEY=$k ;;
    *) KEY=any ;;
  esac
}

# ---------- helper ----------
# rep karakter jumlah -> RET
rep() {
  local i s=''
  for (( i = 0; i < $2; i++ )); do s+=$1; done
  RET=$s
}

# approach NAMA target: geser variabel (skala x100) mendekati target dengan easing
approach() {
  local cur=${!1} d s
  d=$(( $2 - cur ))
  if (( d == 0 )); then return; fi
  if (( ! ANIM )); then eval "$1=$2"; return; fi
  s=$(( d * EASE / 100 ))
  if (( s == 0 )); then s=$(( d > 0 ? 1 : -1 )); (( d > 8 || d < -8 )) && s=$(( s * 8 )); fi
  eval "$1=$(( cur + s ))"
}

# fmt_mb MB -> RET ("512 MB", "15.6 GB", "1.8 TB")
fmt_mb() {
  local mb=$1
  if (( mb < 1024 )); then RET="$mb MB"
  elif (( mb < 1048576 )); then RET="$(( mb / 1024 )).$(( (mb % 1024) * 10 / 1024 )) GB"
  else local gb=$(( mb / 1024 )); RET="$(( gb / 1024 )).$(( (gb % 1024) * 10 / 1024 )) TB"; fi
}

# fmt_uptime detik -> RET
fmt_uptime() {
  local s=$1 d h m
  d=$(( s / 86400 )); h=$(( s % 86400 / 3600 )); m=$(( s % 3600 / 60 ))
  if (( d > 0 )); then RET="$d hari $h jam"
  elif (( h > 0 )); then RET="$h jam $m mnt"
  else RET="$m mnt"; fi
}
