#!/usr/bin/env bash
# Sampler macOS. Memakai sysctl, vm_stat, top, pmset, dan df.

PLAT_SLEEP=0.2   # `top -l 2` sendiri sudah makan ~1 detik
MAC_PAGE=4096
MAC_BOOT=0

plat_static() {
  local s l
  S_PLATFORM=macos
  S_OS="$(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null)"
  S_CPU_MODEL=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
  [[ -z $S_CPU_MODEL ]] && S_CPU_MODEL="CPU $S_ARCH"
  S_CPU_CORES=$(sysctl -n hw.ncpu 2>/dev/null); [[ -z $S_CPU_CORES ]] && S_CPU_CORES=1
  s=$(sysctl -n hw.memsize 2>/dev/null); [[ -n $s ]] && S_MEM_TOTAL=$(( s / 1048576 ))
  s=$(sysctl -n hw.pagesize 2>/dev/null); [[ -n $s ]] && MAC_PAGE=$s
  s=$(sysctl -n kern.boottime 2>/dev/null); s=${s#*sec = }; s=${s%%,*}
  [[ -n $s && $s != *[!0-9]* ]] && MAC_BOOT=$s
  while IFS= read -r l; do
    case $l in
      *'Cycle Count:'*) S_BAT_CYCLES=${l##*: } ;;
      *'Maximum Capacity:'*) s=${l##*: }; S_BAT_HEALTH=${s%\%} ;;
    esac
  done < <(system_profiler SPPowerDataType 2>/dev/null)
}

mac_cpu() {
  local line idle
  line=$(top -l 2 -n 0 -s 1 2>/dev/null | grep 'CPU usage' | tail -1)
  [[ -z $line ]] && return
  idle=${line%%% idle*}; idle=${idle##* }; idle=${idle%%.*}
  [[ -z $idle || $idle == *[!0-9]* ]] && return
  S_CPU=$(( 100 - idle )); (( S_CPU < 0 )) && S_CPU=0
}

mac_mem() {
  local k v act=0 wired=0 comp=0 inact=0 spec=0 free=0 s t u
  while IFS=: read -r k v; do
    v=${v//[ .]/}
    [[ -z $v || $v == *[!0-9]* ]] && continue
    case $k in
      'Pages active') act=$v ;; 'Pages wired down') wired=$v ;;
      'Pages occupied by compressor') comp=$v ;; 'Pages inactive') inact=$v ;;
      'Pages speculative') spec=$v ;; 'Pages free') free=$v ;;
    esac
  done < <(vm_stat 2>/dev/null)
  S_MEM_USED=$(( (act + wired + comp) * MAC_PAGE / 1048576 ))
  S_MEM_CACHE=$(( (inact + spec) * MAC_PAGE / 1048576 ))
  S_MEM_FREE=$(( free * MAC_PAGE / 1048576 ))
  (( S_MEM_TOTAL > 0 )) && S_MEM=$(( (S_MEM_USED * 100 + S_MEM_TOTAL / 2) / S_MEM_TOTAL ))
  (( S_MEM > 100 )) && S_MEM=100
  s=$(sysctl -n vm.swapusage 2>/dev/null)
  t=${s#*total = }; t=${t%%.*}; u=${s#*used = }; u=${u%%.*}
  [[ -n $t && $t != *[!0-9]* ]] && S_SWAP_TOTAL=$t
  [[ -n $u && $u != *[!0-9]* ]] && S_SWAP_USED=$u
}

mac_battery() {
  local l pct
  S_BAT_PRESENT=0
  while IFS= read -r l; do
    case $l in *InternalBattery*) ;; *) continue ;; esac
    pct=${l%%\%*}; pct=${pct##*[!0-9]}
    [[ -z $pct ]] && continue
    S_BAT_PRESENT=1; S_BAT=$pct; S_BAT_TIME=''
    case $l in
      *discharging*) S_BAT_STATE=discharging ;;
      *charged*|*'finishing charge'*) S_BAT_STATE=full ;;
      *charging*) S_BAT_STATE=charging ;;
      *) S_BAT_STATE=full ;;
    esac
    if [[ $l =~ ([0-9]+:[0-9]+)\ remaining ]]; then S_BAT_TIME=${BASH_REMATCH[1]}; fi
    break
  done < <(pmset -g batt 2>/dev/null)
}

plat_first() { :; }

plat_sample() {
  local s now
  mac_cpu; mac_mem
  s=$(sysctl -n vm.loadavg 2>/dev/null); s=${s#\{ }; S_LOAD=${s% \}}
  now=$(date +%s); (( MAC_BOOT > 0 )) && S_UPTIME=$(( now - MAC_BOOT ))
  if (( $1 % 5 == 0 )); then sampler_disks; mac_battery; fi
}
