#!/usr/bin/env bash
# Widget visual. Semua hasil lewat variabel global (tanpa subshell) supaya cepat.

BLK=(' ' ▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
PART=('' ▏ ▎ ▍ ▌ ▋ ▊ ▉)
SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
BR_L=(0 64 68 70 71)
BR_R=(0 128 160 176 184)
DIG0=('█▀█' '▄█ ' '▀▀█' '▀▀█' '█ █' '█▀▀' '█▀▀' '▀▀█' '█▀█' '█▀█')
DIG1=('█ █' ' █ ' '█▀▀' '▀▀█' '▀▀█' '▀▀█' '█▀█' '  █' '█▀█' '▀▀█')
DIG2=('▀▀▀' '▀▀▀' '▀▀▀' '▀▀▀' '  ▀' '▀▀▀' '▀▀▀' '  ▀' '▀▀▀' '▀▀▀')
ECG0=(' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ' '╭' '╮' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ')
ECG1=('─' '─' '─' '─' '─' '─' '─' '─' '╯' '│' '╭' '─' '─' '─' '─' '─' '─' '─')
ECG2=(' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ' ' '╰' '╯' ' ' ' ' ' ' ' ' ' ' ' ' ' ')
ECG_P=18

widgets_init() {
  local i t
  BRAILLE=()
  for (( i = 0; i < 256; i++ )); do
    printf -v t "\\342\\$(( 240 + (i >> 6) ))\\2$(( (i & 63) >> 3 ))$(( i & 7 ))"
    BRAILLE[i]=$t
  done
  BRAILLE[0]=' '
}

# grad_pick status -> array GR_CUR
grad_pick() {
  case $1 in
    2) GR_CUR=("${GRAD_CRIT[@]}") ;;
    1) GR_CUR=("${GRAD_WARN[@]}") ;;
    *) GR_CUR=("${GRAD_OK[@]}") ;;
  esac
}

# w_bar nilai_x100 lebar status [kilau_pos] -> RET
w_bar() {
  local v=$1 w=$2 e full part i s='' g
  (( v < 0 )) && v=0; (( v > 10000 )) && v=10000
  grad_pick "$3"; g=${#GR_CUR[@]}
  e=$(( v * w * 8 / 10000 )); full=$(( e / 8 )); part=$(( e % 8 ))
  s=$BG_TRK
  for (( i = 0; i < full; i++ )); do
    if [[ -n ${4:-} ]] && (( i >= $4 && i < $4 + 3 )); then s+="${C_W}█"
    else s+="${GR_CUR[i * g / w]}█"; fi
  done
  if (( part > 0 )); then s+="${GR_CUR[full * g / w]}${PART[part]}"; full=$(( full + 1 )); fi
  for (( i = full; i < w; i++ )); do s+=' '; done
  RET=$s$R
}

# w_spark lebar -> RET (pakai array GH, nilai 0-100)
w_spark() {
  local w=$1 n=${#GH[@]} i idx v s=''
  for (( i = 0; i < w; i++ )); do
    idx=$(( n - w + i ))
    if (( idx < 0 )); then s+="${C_TRK}▁"; continue; fi
    v=${GH[idx]}; (( v > 100 )) && v=100
    if (( i == w - 1 )); then s+=$C_W; elif (( i >= w - 4 )); then s+=$C_L; else s+=$C_P; fi
    s+=${BLK[1 + v * 7 / 100]}
  done
  RET=$s$R
}

# w_braille lebar tinggi skala(0-100) -> GR[] (pakai array GH)
w_braille() {
  local w=$1 h=$2 sc=$3 n=${#GH[@]} i idx v r c a b base line maxlv g
  local lv
  maxlv=$(( h * 4 )); g=${#GRAD_OK[@]}
  for (( i = 0; i < 2 * w; i++ )); do
    idx=$(( n - 2 * w + i ))
    if (( idx < 0 )); then lv[i]=0; continue; fi
    v=${GH[idx]}; (( v > 100 )) && v=100
    v=$(( v * sc * maxlv / 10000 )); (( v < 1 )) && v=1
    lv[i]=$v
  done
  GR=()
  for (( r = 0; r < h; r++ )); do
    base=$(( (h - 1 - r) * 4 ))
    line=${GRAD_OK[(h - 1 - r) * g / h]}
    for (( c = 0; c < w; c++ )); do
      a=$(( lv[2 * c] - base )); b=$(( lv[2 * c + 1] - base ))
      (( a < 0 )) && a=0; (( a > 4 )) && a=4
      (( b < 0 )) && b=0; (( b > 4 )) && b=4
      if (( r == h - 1 && a == 0 && b == 0 )); then line+="${C_TRK}⣀${GRAD_OK[0]}"
      else line+=${BRAILLE[BR_L[a] | BR_R[b]]}; fi
    done
    GR[r]=$line$R
  done
}

# w_equalizer lebar tinggi -> EQ[] + EQ_LABEL (pakai array EQV, nilai x100)
w_equalizer() {
  local avail=$1 h=$2 n=${#EQV[@]} cw gap r i v e k base line col ch j lbl=''
  if (( n == 0 )); then EQ=(); EQ_LABEL=''; return; fi
  if (( n * 4 <= avail )); then cw=$(( avail / n - 1 )); (( cw > 6 )) && cw=6; gap=1
  elif (( n * 3 <= avail )); then cw=2; gap=1
  elif (( n * 2 <= avail )); then cw=1; gap=1
  else cw=1; gap=0; (( n > avail )) && n=$avail; fi
  EQ=()
  for (( r = 0; r < h; r++ )); do
    base=$(( (h - 1 - r) * 8 )); line=''
    for (( i = 0; i < n; i++ )); do
      v=${EQV[i]}
      e=$(( v * h * 8 / 10000 )); (( e < 1 )) && e=1
      k=$(( e - base )); (( k < 0 )) && k=0; (( k > 8 )) && k=8
      if (( v >= 8500 )); then col=$C_RED; elif (( v >= 6000 )); then col=$C_PINK
      elif (( r * 2 < h )); then col=$C_L; else col=$C_P; fi
      ch=${BLK[k]}
      line+=$col
      for (( j = 0; j < cw; j++ )); do line+=$ch; done
      (( gap )) && line+=' '
    done
    EQ[r]=$line$R
  done
  if (( cw >= 2 )); then
    for (( i = 0; i < n; i++ )); do printf -v v "%-$(( cw + gap ))s" "$i"; lbl+=$v; done
  fi
  EQ_LABEL=$lbl
}

# w_waffle nilai_x100 status -> WF[0..9] (10x10, 1 kotak = 1%)
w_waffle() {
  local v=$1 filled r c idx line g
  filled=$(( (v + 50) / 100 ))
  grad_pick "$2"; g=${#GR_CUR[@]}
  WF=()
  for (( r = 0; r < 10; r++ )); do
    line=''
    for (( c = 0; c < 10; c++ )); do
      idx=$(( r * 10 + c ))
      if (( idx < filled - 1 )); then line+="${GR_CUR[r * g / 10]}■ "
      elif (( idx == filled - 1 )); then line+="${C_W}■ "
      else line+="${C_TRK}■ "; fi
    done
    WF[r]=$line$R
  done
}

# w_battery nilai_x100 mengisi(0/1) tick -> BT[0..3], lebar 28
w_battery() {
  local v=$1 w=24 st pos='' top bar
  if (( v <= 2000 )); then st=2; elif (( v <= 4000 )); then st=1; else st=0; fi
  if (( $2 )); then pos=$(( ($3 / 2) % (w + 6) - 3 )); fi
  rep '─' "$w"; top=$RET
  w_bar "$v" "$w" "$st" "$pos"; bar=$RET
  BT[0]="${C_BORDER}╭${top}╮$R"
  BT[1]="${C_BORDER}│$bar${C_BORDER}│█$R"
  BT[2]="${C_BORDER}│$bar${C_BORDER}│█$R"
  BT[3]="${C_BORDER}╰${top}╯$R"
}

# w_ecg lebar offset -> EC[0..2]
w_ecg() {
  local w=$1 off=$2 i idx a='' b='' c='' col
  for (( i = 0; i < w; i++ )); do
    idx=$(( (i + off) % ECG_P ))
    if (( i * 3 < w )); then col=$C_D; elif (( i * 3 < w * 2 )); then col=$C_P; else col=$C_L; fi
    (( i == w - 1 )) && col=$C_W
    a+=$col${ECG0[idx]}; b+=$col${ECG1[idx]}; c+=$col${ECG2[idx]}
  done
  EC[0]=$a$R; EC[1]=$b$R; EC[2]=$c$R
}

# w_bignum angka -> BN[0..2], BN_W (lebar kolom)
w_bignum() {
  local s=$1 i d a='' b='' c=''
  for (( i = 0; i < ${#s}; i++ )); do
    d=${s:i:1}
    a+="${DIG0[d]} "; b+="${DIG1[d]} "; c+="${DIG2[d]} "
  done
  BN[0]=$a; BN[1]=$b; BN[2]=$c; BN_W=$(( ${#s} * 4 ))
}
