#!/usr/bin/env bash
# Isi panel kanan. Tiap view mengisi array LINES[0..VH-1].

VIEW_NAMES=(Ringkasan CPU Memori Penyimpanan Baterai Sistem 'Tanya AI')
VIEW_TITLES=('RINGKASAN' 'CPU' 'MEMORI' 'PENYIMPANAN' 'BATERAI' 'SISTEM' 'TANYA AI')
VIEW_COUNT=7
AI_VIEW=6

# hero baris nilai_x100 status judul detail : angka besar + bar
hero() {
  local r=$1 pct=$(( ($2 + 50) / 100 )) pad
  status_color "$3"
  w_bignum "$pct"; rep ' ' $(( 12 - BN_W )); pad=$RET
  w_bar "$2" $(( IW - 15 )) "$3"
  LINES[r]="$pad$BOLD$C_W${BN[0]}$R$C_ST%$R  $C_DIM$4"
  LINES[r + 1]="$pad$BOLD$C_W${BN[1]}$R   $RET"
  LINES[r + 2]="$pad$BOLD$C_W${BN[2]}$R   $C_L$5"
}

status_color() {
  case $1 in 2) C_ST=$C_RED ;; 1) C_ST=$C_WARN ;; *) C_ST=$C_OK ;; esac
}

# join_fit lebar bagian... -> RET: gabung dengan " · " selama masih muat ("~" jadi "°")
join_fit() {
  local max=$1 out='' len=0 p
  shift
  for p in "$@"; do
    [[ -z $p ]] && continue
    if (( len == 0 )); then out=$p; len=${#p}
    elif (( len + 5 + ${#p} <= max )); then out+="  ·  $p"; len=$(( len + 5 + ${#p} )); fi
  done
  RET=${out//\~/°}
}

# kv label nilai -> RET
kv() {
  printf -v RET '%-13s' "$1"
  RET="$C_DIM$RET$C_W$2"
}

# metric baris label nilai_x100 status ekor
metric() {
  local lbl pct
  printf -v lbl '%-9s' "$2"
  printf -v pct '%3d%%' $(( ($3 + 50) / 100 ))
  status_color "$4"
  w_bar "$3" "$MBW" "$4"
  LINES[$1]="$C_L$lbl$RET $C_W$pct  $5"
}

view_overview() {
  local st lbl heart off free tail info
  if (( IW >= 64 )); then SPW=20; else SPW=12; fi
  MBW=$(( IW - 16 - SPW ))
  if (( DIRTY || VIEW_AGE == 0 )); then
    GH=("${H_CPU[@]}"); w_spark "$SPW"; V_SP1=$RET
    GH=("${H_MEM[@]}"); w_spark "$SPW"; V_SP2=$RET
  fi
  if (( SCORE >= 80 )); then st=0; lbl='Sehat'
  elif (( SCORE >= 55 )); then st=1; lbl='Waspada'
  else st=2; lbl='Kritis'; fi
  status_color "$st"
  off=$(( ECG_OFF / 100 ))
  if (( ANIM && (off + IW - 15) % ECG_P >= 8 && (off + IW - 15) % ECG_P < 12 )); then heart="$BOLD${C_W}♥"; else heart="${C_ST}♥"; fi
  w_bignum $(( (D_SCORE + 50) / 100 )); rep ' ' $(( 12 - BN_W ))
  w_ecg $(( IW - 15 )) "$off" "$st"
  LINES[0]="${C_DIM}SKOR KESEHATAN   $heart $BOLD$C_ST$lbl$R"
  LINES[1]="$RET$BOLD$C_W${BN[0]}$R   ${EC[0]}"
  LINES[2]="$RET$BOLD$C_W${BN[1]}$R   ${EC[1]}"
  LINES[3]="$RET$BOLD$C_W${BN[2]}$R   ${EC[2]}"
  LINES[4]=''
  status_of "$S_CPU" 70 90; metric 5 CPU "$D_CPU" "$ST" "$V_SP1"
  LINES[6]=''
  status_of "$S_MEM" 75 90; metric 7 Memori "$D_MEM" "$ST" "$V_SP2"
  LINES[8]=''
  fmt_mb $(( (DK_TOTAL0 - DK_USED0) / 1024 )); free=$RET
  (( SPW >= 20 )) && free+=' bebas'
  status_of "$DK_PCT0" 80 92; metric 9 Disk "$D_DISK" "$ST" "$C_DIM$free"
  LINES[10]=''
  if (( S_BAT_PRESENT )); then
    case $S_BAT_STATE in charging) tail='Mengisi daya' ;; discharging) tail='Pakai baterai' ;; *) tail='Penuh' ;; esac
    (( SPW < 20 )) && tail=${tail%% *}
    if (( S_BAT <= 15 )); then st=2; elif (( S_BAT <= 30 )); then st=1; else st=0; fi
    metric 11 Baterai "$D_BAT" "$st" "$C_DIM$tail"
  else
    printf -v lbl '%-9s' Baterai
    LINES[11]="$C_L$lbl${C_DIM}Tidak terdeteksi (desktop / VM)"
  fi
  LINES[12]=''
  LINES[13]="$C_BORDER$HR_IW"
  fmt_uptime "$S_UPTIME"
  join_fit "$IW" "Aktif $RET" "${S_LOAD:+Beban $S_LOAD}" "${S_TEMP:+Suhu $S_TEMP~C}"
  LINES[14]="$C_DIM$RET"
  if (( SCORE >= 80 )); then status_color 0; elif (( SCORE >= 55 )); then status_color 1; else status_color 2; fi
  LINES[15]="${C_ST}● $C_W${TIP:0:IW - 2}"
}

view_cpu() {
  local extra=$(( VH - 16 )) gh eh r i sc info n
  gh=$(( 4 + extra / 2 )); eh=$(( 3 + extra - extra / 2 ))
  join_fit "$IW" "$S_CPU_CORES core" "${S_LOAD:+beban $S_LOAD}" "${S_TEMP:+suhu $S_TEMP~C}"; info=$RET
  LINES[0]="$BOLD$C_W${S_CPU_MODEL:0:IW}$R"
  LINES[1]="$C_DIM$info"
  status_of "$S_CPU" 70 90
  hero 2 "$D_CPU" "$ST" 'PEMAKAIAN CPU' ''
  LINES[5]="${C_DIM}RIWAYAT $(( IW * 2 )) DETIK"
  if (( DIRTY || VIEW_AGE <= 12 )); then
    sc=$(( VIEW_AGE * 9 )); (( sc > 100 || ! ANIM )) && sc=100
    GH=("${H_CPU[@]}"); w_braille "$IW" "$gh" "$sc"
    V_GR=("${GR[@]}")
  fi
  for (( r = 0; r < gh; r++ )); do LINES[6 + r]=${V_GR[r]}; done
  r=$(( 6 + gh ))
  if (( ${#D_CORE[@]} > 0 )); then
    LINES[r]="${C_DIM}PER-CORE"
    EQV=("${D_CORE[@]}")
  else
    LINES[r]="${C_DIM}BEBAN TERAKHIR (per-core tidak tersedia di OS ini)"
    EQV=(); n=${#H_CPU[@]}
    for (( i = (n > 16 ? n - 16 : 0); i < n; i++ )); do EQV+=($(( H_CPU[i] * 100 ))); done
  fi
  w_equalizer "$IW" "$eh"
  for (( i = 0; i < eh; i++ )); do LINES[r + 1 + i]=${EQ[i]}; done
  if (( ${#D_CORE[@]} > 0 )); then LINES[r + 1 + eh]="$C_DIM${EQ_LABEL:0:IW}"; else LINES[r + 1 + eh]=''; fi
}

# memrow baris label MB
memrow() {
  local lbl v pct=0
  printf -v lbl '%-10s' "$2"
  (( S_MEM_TOTAL > 0 )) && pct=$(( $3 * 10000 / S_MEM_TOTAL ))
  (( ANIM && VIEW_AGE < 10 )) && pct=$(( pct * VIEW_AGE / 10 ))
  w_bar "$pct" $(( IW - 22 )) "$4"; v=$RET
  fmt_mb "$3"
  LINES[$1]="$C_L$lbl$v  $C_W$RET"
}

view_mem() {
  local extra=$(( VH - 16 )) gh r sc a t
  gh=$(( 3 + extra ))
  fmt_mb "$S_MEM_TOTAL"; t=$RET
  fmt_mb $(( S_MEM_TOTAL - S_MEM_USED )); a=$RET
  LINES[0]="${C_DIM}Total $C_W$t$C_DIM  ·  Tersedia $C_W$a"
  LINES[1]=''
  status_of "$S_MEM" 75 90
  hero 2 "$D_MEM" "$ST" 'MEMORI TERPAKAI' ''
  LINES[5]=''
  memrow 6 Terpakai "$S_MEM_USED" "$ST"
  memrow 7 Cache "$S_MEM_CACHE" 3
  memrow 8 Bebas "$S_MEM_FREE" 3
  if (( S_SWAP_TOTAL > 0 )); then
    printf -v r '%-10s' Swap
    status_of $(( S_SWAP_USED * 100 / S_SWAP_TOTAL )) 60 85
    w_bar "$D_SWAP" $(( IW - 32 )) "$ST"; sc=$RET
    fmt_mb "$S_SWAP_USED"; a=$RET; fmt_mb "$S_SWAP_TOTAL"
    LINES[9]="$C_L$r$sc  $C_W$a$C_DIM / $RET"
  else
    printf -v r '%-10s' Swap
    LINES[9]="$C_L$r${C_DIM}tidak aktif"
  fi
  LINES[10]=''
  LINES[11]="${C_DIM}RIWAYAT $(( IW * 2 )) DETIK"
  if (( DIRTY || VIEW_AGE <= 12 )); then
    sc=$(( VIEW_AGE * 9 )); (( sc > 100 || ! ANIM )) && sc=100
    GH=("${H_MEM[@]}"); w_braille "$IW" "$gh" "$sc"
    V_GR=("${GR[@]}")
  fi
  for (( r = 0; r < gh; r++ )); do LINES[12 + r]=${V_GR[r]}; done
  LINES[12 + gh]=''
}

view_disk() {
  local i r lbl u t f pct n=${#DK_MOUNT[@]} max
  status_of "$DK_PCT0" 80 92
  if (( D_DISK != V_WF_LAST || DIRTY || VIEW_AGE == 0 )); then
    w_waffle "$D_DISK" "$ST"; V_WF_LAST=$D_DISK
  fi
  fmt_mb $(( DK_USED0 / 1024 )); u=$RET
  fmt_mb $(( (DK_TOTAL0 - DK_USED0) / 1024 )); f=$RET
  fmt_mb $(( DK_TOTAL0 / 1024 )); t=$RET
  w_bignum $(( (D_DISK + 50) / 100 ))
  LINES[0]="${C_DIM}VOLUME UTAMA  $BOLD$C_W${DK_MOUNT[0]:-/}$R$C_DIM   ·  1 kotak = 1%"
  LINES[1]=''
  for (( i = 0; i < 10; i++ )); do LINES[2 + i]="${WF[i]}    "; done
  LINES[2]+="$BOLD$C_W${BN[0]}$R$C_ST%"
  LINES[3]+="$BOLD$C_W${BN[1]}"
  LINES[4]+="$BOLD$C_W${BN[2]}"
  kv Terpakai "$u"; LINES[6]+=$RET
  kv Kosong "$f"; LINES[7]+=$RET
  kv Total "$t"; LINES[8]+=$RET
  if (( ST == 2 )); then LINES[10]+="${C_RED}● Hampir penuh"
  elif (( ST == 1 )); then LINES[10]+="${C_WARN}● Mulai penuh"
  else LINES[10]+="${C_OK}● Ruang aman"; fi
  LINES[12]=''
  max=$(( VH - 13 ))
  for (( i = 1; i <= max; i++ )); do
    r=$(( 12 + i ))
    if (( i < n )); then
      printf -v lbl '%-14s' "${DK_MOUNT[i]:0:13}"
      status_of "${DK_PCT[i]}" 80 92
      w_bar "${D_DK[i]:-0}" $(( IW - 40 )) "$ST"; u=$RET
      printf -v pct '%3d%%' "${DK_PCT[i]}"
      fmt_mb $(( DK_USED[i] / 1024 )); f=$RET; fmt_mb $(( DK_TOTAL[i] / 1024 ))
      LINES[r]="$C_L$lbl$u $C_W$pct  $C_DIM$f / $RET"
    elif (( i == 1 )); then LINES[r]="${C_DIM}Tidak ada volume lain."
    else LINES[r]=''; fi
  done
}

view_bat() {
  local chg=0 st txt hs i
  if (( ! S_BAT_PRESENT )); then
    for (( i = 0; i < VH; i++ )); do LINES[i]=''; done
    rep '─' 24
    LINES[2]="${C_BORDER}╭${RET}╮"
    LINES[3]="${C_BORDER}│                        │█"
    LINES[4]="${C_BORDER}│                        │█"
    LINES[5]="${C_BORDER}╰${RET}╯"
    LINES[7]="$BOLD${C_W}Baterai tidak terdeteksi"
    LINES[8]="${C_DIM}Perangkat ini memakai listrik langsung (desktop/VM),"
    LINES[9]="${C_DIM}atau sistem tidak membuka info baterai."
    return
  fi
  case $S_BAT_STATE in
    charging) chg=1; txt="Mengisi daya ↯" ;;
    discharging) txt='Memakai baterai' ;;
    full) txt='Penuh / terhubung ke listrik' ;;
    *) txt='Tidak diketahui' ;;
  esac
  if (( S_BAT <= 15 )); then st=2; elif (( S_BAT <= 30 )); then st=1; else st=0; fi
  status_color "$st"
  w_battery "$D_BAT" $(( chg && ANIM )) "$TICK" "$st"
  w_bignum $(( (D_BAT + 50) / 100 ))
  LINES[0]="${C_DIM}DAYA BATERAI"
  LINES[1]=''
  LINES[2]="${BT[0]}"
  LINES[3]="${BT[1]}   $BOLD$C_W${BN[0]}$R$C_ST%"
  LINES[4]="${BT[2]}   $BOLD$C_W${BN[1]}"
  LINES[5]="${BT[3]}    $BOLD$C_W${BN[2]}"
  LINES[6]=''
  kv Status "$C_ST$txt"; LINES[7]=$RET
  kv 'Sisa waktu' "${S_BAT_TIME:-–}"; LINES[8]=$RET
  kv Siklus "${S_BAT_CYCLES:-–}"; LINES[9]=$RET
  LINES[10]=''
  if [[ -n $S_BAT_HEALTH ]]; then
    if (( S_BAT_HEALTH < 60 )); then hs=2; elif (( S_BAT_HEALTH < 80 )); then hs=1; else hs=0; fi
    w_bar "$D_BATH" $(( IW - 20 )) "$hs"
    printf -v txt '%-13s' Kesehatan
    LINES[11]="$C_DIM$txt$RET $C_W$S_BAT_HEALTH%"
    LINES[12]="             ${C_DIM}kapasitas sekarang dibanding saat baru"
  else
    kv Kesehatan '–'; LINES[11]=$RET
    LINES[12]=''
  fi
  LINES[13]=''
  if (( st == 2 )); then LINES[14]="${C_RED}● ${C_W}Baterai hampir habis, segera sambungkan charger."
  elif [[ -n $S_BAT_HEALTH ]] && (( S_BAT_HEALTH < 80 )); then LINES[14]="${C_WARN}● ${C_W}Kapasitas baterai sudah menurun."
  else LINES[14]="${C_OK}● ${C_W}Baterai dalam kondisi baik."; fi
  LINES[15]=''
}

view_sys() {
  local p t i
  case $S_PLATFORM in
    wsl) p='Windows (WSL)' ;; macos) p='macOS' ;; linux) p='Linux' ;; *) p='Demo (simulasi)' ;;
  esac
  kv Platform "$p"; LINES[0]=$RET
  kv OS "${S_OS:0:IW - 13}"; LINES[1]=$RET
  kv Kernel "${S_KERNEL:0:IW - 13}"; LINES[2]=$RET
  kv Arsitektur "$S_ARCH"; LINES[3]=$RET
  LINES[4]=''
  kv Host "$S_HOST"; LINES[5]=$RET
  kv Pengguna "$S_USER"; LINES[6]=$RET
  kv Shell "$S_SHELL"; LINES[7]=$RET
  LINES[8]=''
  kv CPU "${S_CPU_MODEL:0:IW - 13}"; LINES[9]=$RET
  kv Core "$S_CPU_CORES"; LINES[10]=$RET
  fmt_mb "$S_MEM_TOTAL"; kv Memori "$RET"; LINES[11]=$RET
  fmt_mb $(( DK_TOTAL0 / 1024 )); kv Penyimpanan "$RET"; LINES[12]=$RET
  LINES[13]=''
  fmt_uptime "$S_UPTIME"; kv Aktif "$RET"; LINES[14]=$RET
  kv Terminal "${COLS}x$ROWS"; LINES[15]=$RET
  if (( TICK % 40 == 0 )) || [[ -z ${V_MON:-} ]]; then
    if mon_pid; then V_MON="${C_OK}berjalan$C_DIM (PID $RET)"; else V_MON="${C_DIM}mati  ·  nyalakan: syswatch monitor start"; fi
  fi
  kv Pemantau "$V_MON"; LINES[16]=$RET
}

view_render() {
  local i
  for (( i = 0; i < VH; i++ )); do LINES[i]=''; done
  case $VIEW in
    0) view_overview ;; 1) view_cpu ;; 2) view_mem ;;
    3) view_disk ;; 4) view_bat ;; 5) view_sys ;; 6) view_ai ;;
  esac
}
