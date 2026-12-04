#!/usr/bin/env bash
# Sampler demo: data SIMULASI untuk presentasi/pengujian (--demo). Bukan data asli.

PLAT_SLEEP=1
DM_CPU=35

plat_static() {
  S_DEMO=1; S_PLATFORM=demo; S_OS='Demo OS 1.0 (simulasi)'
  S_CPU_MODEL='Syswatch Demo CPU @ 3.20GHz'; S_CPU_CORES=8
  S_MEM_TOTAL=16000; S_SWAP_TOTAL=4096; S_TEMP=52
  S_BAT_PRESENT=1; S_BAT=${SYSWATCH_DEMO_BAT:-64}; S_BAT_STATE=charging; S_BAT_HEALTH=91; S_BAT_CYCLES=214; S_BAT_TIME='1:12'
  S_DISKS=$'/|498000000|341000000|68\n/mnt/c|249000000|212000000|85\n/mnt/d|976000000|292000000|30\n'
}
plat_first() { :; }
plat_sample() {
  local i c cores=''
  DM_CPU=$(( DM_CPU + RANDOM % 31 - 15 ))
  (( $1 % 20 > 13 )) && DM_CPU=$(( DM_CPU + 12 ))
  (( DM_CPU < 4 )) && DM_CPU=4; (( DM_CPU > 97 )) && DM_CPU=97
  S_CPU=$DM_CPU
  for (( i = 0; i < 8; i++ )); do
    c=$(( DM_CPU + RANDOM % 51 - 25 )); (( c < 1 )) && c=1; (( c > 100 )) && c=100
    cores+="$c "
  done
  S_CORES=${cores% }
  S_MEM=$(( 58 + RANDOM % 9 )); S_MEM_USED=$(( S_MEM_TOTAL * S_MEM / 100 ))
  S_MEM_CACHE=3100; S_MEM_FREE=$(( S_MEM_TOTAL - S_MEM_USED - S_MEM_CACHE ))
  S_SWAP_USED=$(( 700 + RANDOM % 60 ))
  S_LOAD="$(( DM_CPU / 12 )).$(( RANDOM % 90 + 10 )) 1.42 1.10"
  S_TEMP=$(( 45 + DM_CPU / 3 )); S_UPTIME=$(( 93784 + $1 ))
  (( $1 % 6 == 5 && S_BAT < 100 )) && S_BAT=$(( S_BAT + 1 ))
  return 0
}
