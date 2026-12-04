#!/usr/bin/env bash
# Sampler Linux (termasuk Windows lewat WSL). Hampir semuanya baca /proc dan /sys.

PLAT_SLEEP=1
LX_PT=(); LX_PI=()

plat_static() {
  local k v n=0
  S_PLATFORM=linux
  if grep -qi microsoft /proc/version 2>/dev/null; then S_PLATFORM=wsl; fi
  S_OS=$( . /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-Linux}" )
  while IFS=: read -r k v; do
    case $k in
      processor*) n=$(( n + 1 )) ;;
      'model name'*|Hardware*|'cpu model'*) [[ -z $S_CPU_MODEL ]] && S_CPU_MODEL=${v# } ;;
    esac
  done < /proc/cpuinfo
  (( n > 0 )) && S_CPU_CORES=$n
  [[ -z $S_CPU_MODEL ]] && S_CPU_MODEL="CPU $S_ARCH"
}

lx_cpu() {
  local name u n s i io irq sirq st _ idx idle total dt di pct cores=''
  while read -r name u n s i io irq sirq st _; do
    case $name in cpu*) ;; *) break ;; esac
    idx=${name#cpu}
    if [[ -z $idx ]]; then idx=0; else idx=$(( idx + 1 )); fi
    idle=$(( i + io )); total=$(( u + n + s + i + io + irq + sirq + st ))
    dt=$(( total - ${LX_PT[idx]:-0} )); di=$(( idle - ${LX_PI[idx]:-0} ))
    LX_PT[idx]=$total; LX_PI[idx]=$idle
    if (( dt > 0 )); then pct=$(( (100 * (dt - di) + dt / 2) / dt )); else pct=0; fi
    (( pct < 0 )) && pct=0; (( pct > 100 )) && pct=100
    if (( idx == 0 )); then S_CPU=$pct; else cores+="$pct "; fi
  done < /proc/stat
  S_CORES=${cores% }
}

lx_mem() {
  local k v _ total=0 free=0 avail='' buf=0 cached=0 srec=0 st=0 sf=0
  while read -r k v _; do
    case $k in
      MemTotal:) total=$v ;; MemFree:) free=$v ;; MemAvailable:) avail=$v ;;
      Buffers:) buf=$v ;; Cached:) cached=$v ;; SReclaimable:) srec=$v ;;
      SwapTotal:) st=$v ;; SwapFree:) sf=$v ;;
    esac
  done < /proc/meminfo
  [[ -z $avail ]] && avail=$(( free + buf + cached ))
  (( total > 0 )) || total=1
  S_MEM_TOTAL=$(( total / 1024 )); S_MEM_USED=$(( (total - avail) / 1024 ))
  S_MEM_CACHE=$(( (buf + cached + srec) / 1024 )); S_MEM_FREE=$(( free / 1024 ))
  S_MEM=$(( ((total - avail) * 100 + total / 2) / total ))
  S_SWAP_TOTAL=$(( st / 1024 )); S_SWAP_USED=$(( (st - sf) / 1024 ))
}

lx_battery() {
  local d cap st full design cyc
  S_BAT_PRESENT=0
  for d in /sys/class/power_supply/BAT* /sys/class/power_supply/battery; do
    [[ -r $d/capacity ]] || continue
    read -r cap < "$d/capacity"; st=''
    [[ -r $d/status ]] && read -r st < "$d/status"
    S_BAT_PRESENT=1; S_BAT=$cap
    case $st in
      Charging) S_BAT_STATE=charging ;; Discharging) S_BAT_STATE=discharging ;;
      Full|'Not charging') S_BAT_STATE=full ;; *) S_BAT_STATE=unknown ;;
    esac
    full=''; design=''
    if [[ -r $d/energy_full && -r $d/energy_full_design ]]; then
      read -r full < "$d/energy_full"; read -r design < "$d/energy_full_design"
    elif [[ -r $d/charge_full && -r $d/charge_full_design ]]; then
      read -r full < "$d/charge_full"; read -r design < "$d/charge_full_design"
    fi
    if [[ -n $full && -n $design && $design != *[!0-9]* && $design -gt 0 ]]; then
      S_BAT_HEALTH=$(( full * 100 / design )); (( S_BAT_HEALTH > 100 )) && S_BAT_HEALTH=100
    fi
    if [[ -r $d/cycle_count ]]; then
      read -r cyc < "$d/cycle_count"; [[ $cyc != 0 ]] && S_BAT_CYCLES=$cyc
    fi
    break
  done
}

lx_temp() {
  local f t max=0
  for f in /sys/class/thermal/thermal_zone*/temp; do
    [[ -r $f ]] || continue
    read -r t < "$f" 2>/dev/null || continue
    [[ $t == *[!0-9]* || -z $t ]] && continue
    (( t > max )) && max=$t
  done
  if (( max > 0 )); then S_TEMP=$(( max / 1000 )); else S_TEMP=''; fi
}

plat_first() { lx_cpu; sleep 0.3; }

plat_sample() {
  local a b c _ up
  lx_cpu; lx_mem
  read -r a b c _ < /proc/loadavg; S_LOAD="$a $b $c"
  read -r up _ < /proc/uptime; S_UPTIME=${up%%.*}
  if (( $1 % 5 == 0 )); then sampler_disks; lx_battery; lx_temp; fi
}
