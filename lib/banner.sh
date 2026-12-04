#!/usr/bin/env bash
# Banner "syswatch" + efek kilau (shimmer).

BANNER_H=0
BANNER_W=0

banner_load() {
  local line map i j ch prev s c
  BANNER_TXT=(); BANNER_COL=()
  while IFS= read -r line; do BANNER_TXT+=("$line"); done < "$SW_DIR/assets/banner.txt"
  BANNER_H=${#BANNER_TXT[@]}
  for line in "${BANNER_TXT[@]}"; do (( ${#line} > BANNER_W )) && BANNER_W=${#line}; done
  i=0
  while IFS= read -r map; do
    line=${BANNER_TXT[i]}
    while (( ${#line} < BANNER_W )); do line+=' '; done
    BANNER_TXT[i]=$line
    s=''; prev=''
    for (( j = 0; j < BANNER_W; j++ )); do
      ch=${map:j:1}
      if [[ $ch != "$prev" && -n $ch && $ch != ' ' ]]; then
        case $ch in W) c=$BOLD$C_W ;; L) c=$R$C_L ;; P) c=$R$C_P ;; *) c=$R$C_D ;; esac
        s+=$c; prev=$ch
      fi
      s+=${line:j:1}
    done
    BANNER_COL[i]=$s$R
    (( i++ ))
  done < "$SW_DIR/assets/banner.map"
}

# banner_draw baris kolom [posisi_kilau]
banner_draw() {
  local i x n seg
  for (( i = 0; i < BANNER_H; i++ )); do
    at $(( $1 + i )) "$2"; OUT+=${BANNER_COL[i]}
    if [[ -n ${3:-} ]]; then
      x=$(( $3 - i * 2 )); n=7
      if (( x < 0 )); then n=$(( n + x )); x=0; fi
      if (( n > 0 && x < BANNER_W )); then
        seg=${BANNER_TXT[i]:x:n}
        at $(( $1 + i )) $(( $2 + x )); OUT+="$BOLD$C_W$seg$R"
      fi
    fi
  done
}
