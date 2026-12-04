#!/usr/bin/env bash
# Tata letak, data, menu, dan loop utama.

VIEW=0; VIEW_AGE=0; TICK=0; DIRTY=1; FULL=1
HL=0; ECG_OFF=0; SH_POS=''; SH_NEXT=60
D_CPU=0; D_MEM=0; D_SWAP=0; D_DISK=0; D_BAT=0; D_BATH=0; D_SCORE=0
D_CORE=(); D_DK=(); T_CORE=()
H_CPU=(); H_MEM=(); HMAX=260
DK_MOUNT=(); DK_TOTAL=(); DK_USED=(); DK_PCT=()
DK_TOTAL0=0; DK_USED0=0; DK_PCT0=0
SCORE=100; TIP=''; V_WF_LAST=-1
LINES=(); PREV_L=(); PREV_S=()

data_load() {
  local prev=$S_SEQ line n rest p=0 worst=0 d
  [[ -r $DATA_FILE ]] || return 1
  . "$DATA_FILE" 2>/dev/null || return 1
  [[ $S_SEQ == "$prev" ]] && return 0
  DIRTY=1
  H_CPU+=("$S_CPU"); H_MEM+=("$S_MEM")
  if (( ${#H_CPU[@]} > HMAX )); then H_CPU=("${H_CPU[@]:1}"); H_MEM=("${H_MEM[@]:1}"); fi
  T_CORE=($S_CORES)
  DK_MOUNT=(); DK_TOTAL=(); DK_USED=(); DK_PCT=()
  while IFS='|' read -r line n rest p; do
    [[ -z $line ]] && continue
    DK_MOUNT+=("$line"); DK_TOTAL+=("$n"); DK_USED+=("$rest"); DK_PCT+=("$p")
  done <<< "$S_DISKS"
  DK_TOTAL0=${DK_TOTAL[0]:-0}; DK_USED0=${DK_USED[0]:-0}; DK_PCT0=${DK_PCT[0]:-0}

  # skor kesehatan: 100 dikurangi penalti tiap komponen
  p=0; TIP='Semua komponen dalam kondisi baik.'
  if (( S_CPU > 60 )); then d=$(( (S_CPU - 60) / 2 )); p=$(( p + d ))
    (( d > worst )) && { worst=$d; TIP='CPU sedang bekerja berat.'; }; fi
  if (( S_MEM > 70 )); then d=$(( (S_MEM - 70) * 8 / 10 )); p=$(( p + d ))
    (( d > worst )) && { worst=$d; TIP='Memori hampir penuh, tutup aplikasi yang berat.'; }; fi
  if (( DK_PCT0 > 75 )); then d=$(( DK_PCT0 - 75 )); p=$(( p + d ))
    (( d > worst )) && { worst=$d; TIP='Penyimpanan hampir penuh, hapus file tak terpakai.'; }; fi
  if [[ -n $S_TEMP ]] && (( S_TEMP > 75 )); then d=$(( S_TEMP - 75 )); p=$(( p + d ))
    (( d > worst )) && { worst=$d; TIP='Suhu tinggi, pastikan ventilasi tidak tertutup.'; }; fi
  if [[ -n $S_BAT_HEALTH ]] && (( S_BAT_HEALTH < 80 )); then d=$(( (80 - S_BAT_HEALTH) / 2 )); p=$(( p + d ))
    (( d > worst )) && { worst=$d; TIP='Kapasitas baterai sudah menurun.'; }; fi
  if (( S_BAT_PRESENT )) && [[ $S_BAT_STATE == discharging ]] && (( S_BAT < 15 )); then p=$(( p + 10 ))
    (( 10 > worst )) && { worst=10; TIP='Baterai hampir habis, sambungkan charger.'; }; fi
  SCORE=$(( 100 - p )); (( SCORE < 5 )) && SCORE=5
  return 0
}

animate() {
  local i cur d s t n
  approach D_CPU $(( S_CPU * 100 )); approach D_MEM $(( S_MEM * 100 ))
  approach D_DISK $(( DK_PCT0 * 100 )); approach D_BAT $(( S_BAT * 100 ))
  approach D_SCORE $(( SCORE * 100 )); approach D_BATH $(( ${S_BAT_HEALTH:-0} * 100 ))
  if (( S_SWAP_TOTAL > 0 )); then approach D_SWAP $(( S_SWAP_USED * 10000 / S_SWAP_TOTAL )); fi
  approach HL $(( VIEW * 200 ))
  n=${#T_CORE[@]}
  (( ${#D_CORE[@]} > n )) && D_CORE=()
  for (( i = 0; i < n; i++ )); do
    DTMP=${D_CORE[i]:-0}; approach DTMP $(( T_CORE[i] * 100 )); D_CORE[i]=$DTMP
  done
  n=${#DK_PCT[@]}
  for (( i = 1; i < n; i++ )); do
    DTMP=${D_DK[i]:-0}; approach DTMP $(( DK_PCT[i] * 100 )); D_DK[i]=$DTMP
  done
  # detak: makin berat CPU, makin cepat
  (( ANIM )) && ECG_OFF=$(( ECG_OFF + (35 + S_CPU * 2) * STEP ))
  # kilau banner berkala
  if (( SHOW_BANNER && ANIM )); then
    if [[ -n $SH_POS ]]; then
      SH_POS=$(( SH_POS + 5 * STEP ))
      (( SH_POS > BANNER_W + 24 )) && { SH_POS=''; SH_NEXT=$(( TICK + 240 )); SH_CLEAN=1; }
    elif (( TICK >= SH_NEXT )); then SH_POS=-6; fi
  fi
}

set_view() {
  (( $1 == VIEW )) && return
  VIEW=$1; VIEW_AGE=0; DIRTY=1; TITLE_DIRTY=1
  D_CPU=0; D_MEM=0; D_SWAP=0; D_DISK=0; D_BAT=0; D_BATH=0; D_SCORE=0; D_CORE=(); D_DK=()
}

layout() {
  local used
  TOO_SMALL=0; (( COLS < 78 || ROWS < 22 )) && TOO_SMALL=1
  TW=$COLS; (( TW > 104 )) && TW=104
  X0=$(( (COLS - TW) / 2 + 1 ))
  if (( ROWS >= BANNER_H + 24 && COLS >= BANNER_W + 2 )); then SHOW_BANNER=1; HEAD_H=$(( BANNER_H + 1 ))
  else SHOW_BANNER=0; HEAD_H=2; fi
  PH=$(( ROWS - HEAD_H - 1 )); (( PH > 24 )) && PH=24
  IH=$(( PH - 2 ))
  used=$(( HEAD_H + PH + 1 )); Y0=$(( (ROWS - used) / 2 + 1 ))
  PY=$(( Y0 + HEAD_H ))
  SW=20; PX=$(( X0 + SW )); PW=$(( TW - SW )); IW=$(( PW - 4 ))
  if (( IH >= 18 )); then PAD_TOP=1; else PAD_TOP=0; fi
  VH=$(( IH - PAD_TOP ))
  rep '─' $(( SW - 2 )); HR_SIDE=$RET
  rep '─' $(( PW - 2 )); HR_PANEL=$RET
  rep '─' "$IW"; HR_IW=$RET
  rep ' ' $(( SW - 2 )); SP_SIDE=$RET
  FULL=1; PREV_L=(); PREV_S=(); V_WF_LAST=-1; DIRTY=1
}

draw_title() {
  local t=${VIEW_TITLES[VIEW]} n
  n=$(( PW - 5 - ${#t} ))
  at "$PY" "$PX"; OUT+="${C_BORDER}╭─ $BOLD$C_W$t$R $C_BORDER${HR_PANEL:0:n}╮$R"
}

draw_chrome() {
  local info a
  OUT+="${ESC}[2J"
  if (( ! SHOW_BANNER )); then
    info="$S_HOST · $S_OS"; info=${info:0:TW - 34}
    at "$Y0" "$X0"; OUT+=" ${C_P}◆ $BOLD${C_W}syswatch$R  ${C_L}boy · fiki$R"
    at "$Y0" $(( X0 + TW - ${#info} - 1 )); OUT+="$C_DIM$info$R"
  fi
  at "$PY" "$X0"; OUT+="${C_BORDER}╭─ ${C_L}MENU $C_BORDER${HR_SIDE:0:SW - 9}╮$R"
  at $(( PY + PH - 1 )) "$X0"; OUT+="${C_BORDER}╰${HR_SIDE}╯╰${HR_PANEL}╯$R"
  draw_title
}

draw_footer() {
  local a
  if (( ANIM )); then a='on'; else a='off'; fi
  at $(( PY + PH )) "$X0"; OUT+="${ESC}[2K"
  if (( VIEW == AI_VIEW )); then
    OUT+=" ${C_L}Enter$C_DIM kirim   ${C_L}Esc$C_DIM hapus   ${C_L}↑↓$C_DIM pindah menu"
  else
    OUT+=" ${C_L}↑↓$C_DIM pilih   ${C_L}1-7$C_DIM lompat   ${C_L}a$C_DIM animasi: $a   ${C_L}q$C_DIM keluar"
  fi
  (( S_DEMO )) && OUT+="   ${C_PINK}● DEMO (data simulasi)"
  OUT+=$R
}

# side_row j -> RET (isi baris sidebar, lebar pas SW-2)
side_row() {
  local j=$1 idx=-1 hlrow lbl st
  hlrow=$(( 1 + (HL + 50) / 100 ))
  if (( j >= 1 && (j - 1) % 2 == 0 && (j - 1) / 2 < VIEW_COUNT )); then idx=$(( (j - 1) / 2 )); fi
  if (( idx >= 0 )); then
    printf -v lbl '%-12s' "${VIEW_NAMES[idx]}"
    if (( j == hlrow )); then RET="$BG_HL$BOLD$C_W ▌ $lbl $(( idx + 1 )) $R"
    elif (( idx == VIEW )); then RET="   $C_W$lbl $C_DIM$(( idx + 1 )) $R"
    else RET="   $C_DIM$lbl $C_BORDER$(( idx + 1 )) $R"; fi
  elif (( j == hlrow )); then RET="$BG_HL$SP_SIDE$R"
  elif (( j == IH - 2 )); then
    if (( SCORE >= 80 )); then st=$C_OK; lbl='Sehat'; elif (( SCORE >= 55 )); then st=$C_WARN; lbl='Waspada'; else st=$C_RED; lbl='Kritis'; fi
    printf -v lbl '%-3s %-10s' "$SCORE" "$lbl"
    RET=" ${st}♥ $C_W$lbl $R"
  else RET=$SP_SIDE; fi
}

render() {
  local i s l vis row
  OUT=''
  if (( TOO_SMALL )); then
    if (( FULL )); then
      OUT+="${ESC}[2J"; at 1 1
      OUT+="${C_P}◆ ${C_W}syswatch$R  Terminal terlalu kecil (${COLS}x$ROWS). Perbesar minimal 78x22."
      FULL=0; flush
    fi
    return
  fi
  if (( FULL )); then draw_chrome; draw_footer; SH_CLEAN=1; TITLE_DIRTY=0; fi
  if (( TITLE_DIRTY )); then draw_title; draw_footer; TITLE_DIRTY=0; fi
  if (( SHOW_BANNER )) && { [[ -n $SH_POS ]] || (( SH_CLEAN )); }; then
    banner_draw "$Y0" $(( (COLS - BANNER_W) / 2 + 1 )) "$SH_POS"; SH_CLEAN=0
    at $(( Y0 + 9 )) $(( (COLS - BANNER_W) / 2 + 28 ))
    OUT+="${C_L}boy · fiki$C_DIM  ·  pemantau kesehatan laptop$R"
  fi
  view_render
  if (( ANIM )); then vis=$(( 2 + VIEW_AGE * 2 )); else vis=$IH; fi
  for (( i = 0; i < IH; i++ )); do
    row=$(( PY + 1 + i ))
    side_row "$i"; s=$RET
    if (( FULL )) || [[ $s != "${PREV_S[i]}" ]]; then
      at "$row" "$X0"; OUT+="${C_BORDER}│$R$s${C_BORDER}│$R"; PREV_S[i]=$s
    fi
    if (( i < vis && i >= PAD_TOP )); then l=${LINES[i - PAD_TOP]}; else l=''; fi
    if (( FULL )) || [[ $l != "${PREV_L[i]}" ]]; then
      at "$row" "$PX"; OUT+="${C_BORDER}│$R $l$R${ESC}[K"
      at "$row" $(( PX + PW - 1 )); OUT+="${C_BORDER}│$R"; PREV_L[i]=$l
    fi
  done
  FULL=0; DIRTY=0
  flush
}

main_loop() {
  layout
  data_load
  while :; do
    if (( VIEW == AI_VIEW )); then
      # Di menu Tanya AI semua huruf dan angka masuk ke kotak input; hanya panah yang pindah menu.
      read_key 1
      if ai_key "$KEY_RAW"; then KEY=''; fi
      ai_poll
    else read_key; fi
    case $KEY in
      up) set_view $(( (VIEW + VIEW_COUNT - 1) % VIEW_COUNT )) ;;
      down) set_view $(( (VIEW + 1) % VIEW_COUNT )) ;;
      quit) return 0 ;;
      anim) ANIM=$(( ! ANIM )); FULL=1; SH_POS='' ;;
      [1-9]) (( KEY <= VIEW_COUNT )) && set_view $(( KEY - 1 )) ;;
    esac
    if (( RESIZED )); then RESIZED=0; term_size; layout; fi
    (( TICK % 4 == 0 )) && data_load
    animate
    render
    TICK=$(( TICK + STEP )); VIEW_AGE=$(( VIEW_AGE + STEP ))
  done
}
