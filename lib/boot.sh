#!/usr/bin/env bash
# Layar pembuka: banner berkilau + pemindaian komponen.

boot_run() {
  local labels=('Mendeteksi sistem operasi' 'Memindai CPU' 'Memindai memori' 'Memindai penyimpanan' 'Memeriksa baterai' 'Menyiapkan dashboard')
  local n=6 step=0 hold=0 t=0 i by bx ly lx detail lbl pos sweep
  OUT="${ESC}[2J"
  while :; do
    read_key
    [[ $KEY == quit ]] && exit 0
    [[ -n $KEY ]] && break
    if (( RESIZED )); then RESIZED=0; term_size; OUT+="${ESC}[2J"; fi
    (( S_SEQ > 0 )) || data_load
    if (( ROWS >= BANNER_H + n + 5 && COLS >= BANNER_W + 2 )); then
      by=$(( (ROWS - BANNER_H - n - 3) / 2 + 1 )); bx=$(( (COLS - BANNER_W) / 2 + 1 ))
      sweep=$(( BANNER_W + 50 )); pos=$(( (t * 5) % sweep - 8 ))
      banner_draw "$by" "$bx" "$pos"
      at $(( by + 9 )) $(( bx + 27 )); OUT+="${C_L}boy · fiki$C_DIM  ·  pemantau kesehatan laptop$R"
      ly=$(( by + BANNER_H + 2 ))
    else
      by=$(( (ROWS - n - 2) / 2 + 1 )); (( by < 1 )) && by=1
      at "$by" $(( (COLS - 22) / 2 + 1 )); OUT+="${C_P}◆ $BOLD${C_W}syswatch$R  ${C_L}boy · fiki$R"
      ly=$(( by + 2 ))
    fi
    lx=$(( (COLS - 50) / 2 + 1 )); (( lx < 1 )) && lx=1
    for (( i = 0; i < n; i++ )); do
      printf -v lbl '%-27s' "${labels[i]}"
      at $(( ly + i )) "$lx"
      if (( i < step )); then
        case $i in
          0) detail=$S_OS ;; 1) detail="$S_CPU_CORES core" ;;
          2) fmt_mb "$S_MEM_TOTAL"; detail=$RET ;;
          3) detail="${#DK_MOUNT[@]} volume" ;;
          4) if (( S_BAT_PRESENT )); then detail="$S_BAT%"; else detail='tidak ada'; fi ;;
          *) detail='siap' ;;
        esac
        OUT+="${C_P}✓ $C_W$lbl$C_DIM${detail:0:22}$R${ESC}[K"
      elif (( i == step )); then
        OUT+="$C_L${SPIN[(t / 2) % 10]} $BOLD$C_W$lbl$R${ESC}[K"
      else
        OUT+="${C_TRK}· $lbl$R${ESC}[K"
      fi
    done
    flush
    (( step >= n )) && { hold=$(( hold + STEP )); (( hold > 8 )) && break; }
    if (( step < n )); then
      hold=$(( hold + STEP ))
      if (( hold >= 8 && S_SEQ > 0 )); then step=$(( step + 1 )); hold=0; fi
    fi
    t=$(( t + STEP ))
  done
}
