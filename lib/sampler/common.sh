#!/usr/bin/env bash
# Sampler: proses latar yang mengambil data sistem tiap ~1 detik dan
# menuliskannya ke file, supaya animasi UI tidak pernah tersendat.

sampler_defaults() {
  S_SEQ=0; S_PLATFORM=''; S_OS=''; S_KERNEL=''; S_HOST=''; S_ARCH=''; S_USER=''; S_SHELL=''
  S_UPTIME=0; S_CPU_MODEL=''; S_CPU_CORES=1; S_CPU=0; S_CORES=''; S_LOAD=''; S_TEMP=''
  S_MEM_TOTAL=0; S_MEM_USED=0; S_MEM_CACHE=0; S_MEM_FREE=0; S_MEM=0
  S_SWAP_TOTAL=0; S_SWAP_USED=0; S_DISKS=''
  S_BAT_PRESENT=0; S_BAT=0; S_BAT_STATE=''; S_BAT_HEALTH=''; S_BAT_CYCLES=''; S_BAT_TIME=''
  S_DEMO=0
}

sampler_emit() {
  local v
  S_SEQ=$(( S_SEQ + 1 ))
  for v in ${!S_*}; do printf '%s=%q\n' "$v" "${!v}"; done > "$DATA_FILE.tmp" \
    && mv -f "$DATA_FILE.tmp" "$DATA_FILE"
}

sampler_common_static() {
  S_KERNEL=$(uname -r 2>/dev/null)
  S_HOST=$(hostname 2>/dev/null); S_HOST=${S_HOST%%.*}
  S_ARCH=$(uname -m 2>/dev/null)
  S_USER=${USER:-$(id -un 2>/dev/null)}
  S_SHELL=${SHELL##*/}
}

# sampler_disks: isi S_DISKS dengan baris "mount|totalKB|usedKB|persen"
sampler_disks() {
  local fs blocks used avail cap mount out='' n=0 seen=' ' label
  local has_data=0
  [[ $S_PLATFORM == macos && -d /System/Volumes/Data ]] && has_data=1
  while read -r fs blocks used avail cap mount; do
    [[ $blocks == *[!0-9]* || -z $blocks ]] && continue
    (( blocks == 0 )) && continue
    label=$mount
    case $mount in
      /) (( has_data )) && continue ;;
      /System/Volumes/Data) label=/ ;;
      /System/*|/private/*|/boot*|/snap/*|/var/lib/*|/run/*|/dev*|/sys*|/proc*|/usr/lib/wsl*|/mnt/wsl*|/etc/*) continue ;;
      *)
        case $fs in
          /dev/loop*) continue ;;
          /dev/*|drvfs|[A-Za-z]:*) ;;
          *) continue ;;
        esac ;;
    esac
    case $seen in *" $fs "*) continue ;; esac
    seen+="$fs "
    out+="$label|$blocks|$used|$(( (used * 100 + (used + avail) / 2) / (used + avail > 0 ? used + avail : 1) ))"$'\n'
    n=$(( n + 1 )); (( n >= 6 )) && break
  done < <(df -kP 2>/dev/null)
  S_DISKS=$out
}

sampler_run() {
  local os i=0
  sampler_defaults
  if (( DEMO )); then . "$SW_DIR/lib/sampler/demo.sh"
  else
    os=$(uname -s 2>/dev/null)
    case $os in
      Darwin) . "$SW_DIR/lib/sampler/macos.sh" ;;
      *) . "$SW_DIR/lib/sampler/linux.sh" ;;
    esac
  fi
  sampler_common_static
  plat_static
  plat_first
  while :; do
    plat_sample "$i"
    sampler_emit
    (( ONCE )) && return 0
    kill -0 "$MAIN_PID" 2>/dev/null || exit 0
    sleep "$PLAT_SLEEP"
    i=$(( i + 1 ))
  done
}
