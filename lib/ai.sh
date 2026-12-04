#!/usr/bin/env bash
# Tanya AI: kirim pertanyaan + data laptop saat ini ke API chat (format OpenAI),
# lalu tampilkan jawabannya. Permintaan berjalan di proses latar supaya UI tidak macet.
#
# Pengaturan (variabel lingkungan, atau baris NAMA=nilai di ~/.syswatch/config):
#   SYSWATCH_AI_KEY    API key
#   SYSWATCH_AI_URL    alamat endpoint chat completions
#   SYSWATCH_AI_MODEL  nama model

AI_DEF_URL='https://generativelanguage.googleapis.com/v1beta/openai/chat/completions'
AI_DEF_MODEL='gemini-3.8-flash'
AI_INPUT=''; AI_BUSY=0; AI_PID=''
AI_ROLE=(); AI_TEXT=(); AI_WRAP=(); AI_WRAP_W=0; AI_WRAP_N=-1
AI_MAX_INPUT=300

ai_config() {
  local k v f=${SYSWATCH_HOME:-$HOME/.syswatch}/config
  AI_KEY=${SYSWATCH_AI_KEY:-}; AI_URL=${SYSWATCH_AI_URL:-}; AI_MODEL=${SYSWATCH_AI_MODEL:-}
  if [[ -r $f ]]; then
    while IFS='=' read -r k v; do
      v=${v%$'\r'}; v=${v#[\"\']}; v=${v%[\"\']}
      case $k in
        SYSWATCH_AI_KEY) [[ -z $AI_KEY ]] && AI_KEY=$v ;;
        SYSWATCH_AI_URL) [[ -z $AI_URL ]] && AI_URL=$v ;;
        SYSWATCH_AI_MODEL) [[ -z $AI_MODEL ]] && AI_MODEL=$v ;;
      esac
    done < "$f"
  fi
  # Tanpa key hanya boleh kalau endpoint diatur sendiri (misalnya Ollama lokal).
  AI_READY=0
  [[ -n $AI_KEY || -n $AI_URL ]] && AI_READY=1
  [[ -z $AI_URL ]] && AI_URL=$AI_DEF_URL
  [[ -z $AI_MODEL ]] && AI_MODEL=$AI_DEF_MODEL
}

# json_esc teks -> RET (isi string JSON, tanpa tanda kutip luar)
json_esc() {
  local s=$1 bs='\'
  s=${s//$'\r'/}
  s=${s//"$bs"/"$bs$bs"}
  s=${s//\"/"$bs"\"}
  s=${s//$'\n'/"${bs}n"}
  s=${s//$'\t'/ }
  RET=$s
}

# ai_context -> RET: ringkasan kondisi laptop saat ini untuk dikirim ke AI
ai_context() {
  local c u t line n rest p top
  fmt_mb "$S_MEM_USED"; u=$RET; fmt_mb "$S_MEM_TOTAL"; t=$RET
  c="Sistem operasi: $S_OS ($S_PLATFORM, $S_ARCH)."$'\n'
  c+="CPU: $S_CPU_MODEL, $S_CPU_CORES core, pemakaian $S_CPU%, load average $S_LOAD."$'\n'
  c+="Memori: $u terpakai dari $t ($S_MEM%)."
  if (( S_SWAP_TOTAL > 0 )); then c+=" Swap $S_SWAP_USED MB dari $S_SWAP_TOTAL MB."; fi
  c+=$'\n'
  while IFS='|' read -r line n rest p; do
    [[ -z $line ]] && continue
    fmt_mb $(( (n - rest) / 1024 ))
    c+="Penyimpanan $line: terpakai $p%, sisa $RET."$'\n'
  done <<< "$S_DISKS"
  if (( S_BAT_PRESENT )); then
    c+="Baterai: $S_BAT%, status $S_BAT_STATE"
    [[ -n $S_BAT_HEALTH ]] && c+=", kesehatan $S_BAT_HEALTH%"
    [[ -n $S_BAT_CYCLES ]] && c+=", $S_BAT_CYCLES siklus"
    c+="."$'\n'
  else c+="Baterai: tidak terdeteksi."$'\n'; fi
  if [[ -n $S_TEMP ]]; then c+="Suhu: $S_TEMP C."$'\n'; else c+="Suhu: tidak terbaca."$'\n'; fi
  fmt_uptime "$S_UPTIME"; c+="Menyala selama: $RET."$'\n'
  c+="Skor kesehatan Syswatch: $SCORE/100. $TIP"$'\n'
  if (( S_DEMO )); then
    top=$'41.0% CPU, 12.5% RAM, browser\n9.2% CPU, 8.1% RAM, editor-kode\n3.0% CPU, 6.4% RAM, aplikasi-chat'
  else
    top=$(ps -Ao pcpu,pmem,comm 2>/dev/null | sort -rn | head -n 6 |
      awk '{ c=$1; m=$2; $1=""; $2=""; sub(/^ +/, ""); n=split($0, a, "/"); print c "% CPU, " m "% RAM, " a[n] }')
  fi
  [[ -n $top ]] && c+="Proses terberat:"$'\n'"$top"$'\n'
  RET=$c
}

# ai_extract: baca respons JSON dari stdin, tulis isi jawaban dalam bentuk
# yang aman untuk printf '%b'. Status keluar 1 kalau tidak ada jawaban.
ai_extract() {
  LC_ALL=C awk '
    function hex(h,  i, n, d) {
      n = 0; h = tolower(h)
      for (i = 1; i <= length(h); i++) { d = index("0123456789abcdef", substr(h, i, 1)); if (d == 0) return -1; n = n * 16 + d - 1 }
      return n
    }
    function oct(b) { return sprintf("\\0%03o", b) }
    function utf8(cp) {
      if (cp < 128) return oct(cp)
      if (cp < 2048) return oct(192 + int(cp / 64)) oct(128 + cp % 64)
      if (cp < 65536) return oct(224 + int(cp / 4096)) oct(128 + int(cp / 64) % 64) oct(128 + cp % 64)
      return oct(240 + int(cp / 262144)) oct(128 + int(cp / 4096) % 64) oct(128 + int(cp / 64) % 64) oct(128 + cp % 64)
    }
    function str(s, key,  i, c, e, out, cp, lo) {
      if (!match(s, "\"" key "\"[ \t\r\n]*:[ \t\r\n]*\"")) return ""
      i = RSTART + RLENGTH; out = ""; found = 1
      while (i <= length(s)) {
        c = substr(s, i, 1)
        if (c == "\"") break
        if (c == "\\") {
          e = substr(s, i + 1, 1); i += 2
          if (e == "n") out = out "\\n"
          else if (e == "t") out = out " "
          else if (e == "r" || e == "b" || e == "f") out = out ""
          else if (e == "u") {
            cp = hex(substr(s, i, 4)); i += 4
            if (cp >= 55296 && cp <= 56319 && substr(s, i, 2) == "\\u") {
              lo = hex(substr(s, i + 2, 4))
              if (lo >= 56320 && lo <= 57343) { cp = 65536 + (cp - 55296) * 1024 + (lo - 56320); i += 6 }
            }
            if (cp >= 32) out = out utf8(cp)
          }
          else if (e == "\\") out = out "\\\\"
          else out = out e
          continue
        }
        if (c == "\n") out = out "\\n"; else out = out c
        i++
      }
      return out
    }
    { s = s $0 "\n" }
    END {
      found = 0; r = str(s, "content")
      if (found && r != "") { printf "%s", r; exit 0 }
      found = 0; r = str(s, "message")
      if (found && r != "") { printf "Layanan AI menolak permintaan: %s", r; exit 1 }
      exit 2
    }'
}

# ai_request file_jawaban: kirim percakapan (AI_ROLE/AI_TEXT) dan tulis jawabannya ke file
ai_request() {
  local out=$1 dir=$SW_TMP body i n start sys ans rc
  if ! command -v curl >/dev/null 2>&1; then
    printf '%s\n' 'Perintah curl tidak ditemukan. Pasang curl dulu.' > "$out.tmp"; mv -f "$out.tmp" "$out"; return 1
  fi
  ai_context
  sys="Kamu adalah asisten di dalam Syswatch, aplikasi terminal pemantau kesehatan laptop. Jawab dalam bahasa Indonesia yang mudah dipahami, paling banyak 8 kalimat, teks polos tanpa markdown dan tanpa emoji. Dasarkan jawaban pada data laptop di bawah ini dan sebut angkanya bila relevan. Beri langkah yang bisa langsung dilakukan pengguna. Kalau pertanyaan tidak berhubungan dengan komputer, jawab singkat saja."$'\n\n'"Data laptop saat ini:"$'\n'"$RET"
  json_esc "$AI_MODEL"; body="{\"model\":\"$RET\",\"messages\":["
  json_esc "$sys"; body+="{\"role\":\"system\",\"content\":\"$RET\"}"
  n=${#AI_TEXT[@]}; start=$(( n > 7 ? n - 7 : 0 ))
  for (( i = start; i < n; i++ )); do
    [[ ${AI_ROLE[i]} == error ]] && continue
    json_esc "${AI_TEXT[i]}"; body+=",{\"role\":\"${AI_ROLE[i]}\",\"content\":\"$RET\"}"
  done
  body+="]}"
  printf '%s' "$body" | LC_ALL=C tr -d '\000-\010\013-\037' > "$dir/ai.req"
  # Key ditaruh di file konfigurasi curl, bukan di argumen, supaya tidak terlihat di daftar proses.
  : > "$dir/ai.curl"
  [[ -n $AI_KEY ]] && printf 'header = "Authorization: Bearer %s"\n' "$AI_KEY" > "$dir/ai.curl"
  curl -sS --max-time "${SYSWATCH_AI_TIMEOUT:-60}" -K "$dir/ai.curl" -H 'Content-Type: application/json' \
    --data-binary "@$dir/ai.req" -o "$dir/ai.resp" "$AI_URL" 2> "$dir/ai.err"
  rc=$?
  rm -f "$dir/ai.curl"
  if (( rc != 0 )); then
    printf 'Gagal menghubungi layanan AI (curl %s). Periksa koneksi internet dan SYSWATCH_AI_URL.\n' "$rc" > "$out.tmp"
    mv -f "$out.tmp" "$out"; return 1
  fi
  ans=$(ai_extract < "$dir/ai.resp"); rc=$?
  if (( rc == 2 )); then ans='Jawaban dari layanan AI tidak bisa dibaca. Periksa SYSWATCH_AI_URL dan SYSWATCH_AI_MODEL.'; fi
  printf '%b\n' "$ans" > "$out.tmp"; mv -f "$out.tmp" "$out"
  return "$rc"
}

ai_add() { AI_ROLE+=("$1"); AI_TEXT+=("$2"); AI_WRAP_N=-1; DIRTY=1; }

# ai_send: kirim isi kotak input
ai_send() {
  local q=$AI_INPUT
  q=${q#"${q%%[! ]*}"}; q=${q%"${q##*[! ]}"}
  [[ -z $q ]] && return
  (( AI_BUSY )) && return
  AI_INPUT=''
  ai_add user "$q"
  if (( ! AI_READY )); then
    ai_add error 'API key belum diisi. Keluar dulu (q dari menu lain), jalankan: export SYSWATCH_AI_KEY="key-kamu", lalu buka Syswatch lagi. Cara lengkapnya ada di README.'
    return
  fi
  rm -f "$SW_TMP/ai.ans"
  ( ai_request "$SW_TMP/ai.ans" ) &
  AI_PID=$!; AI_BUSY=1
}

# ai_poll: dipanggil tiap frame; ambil jawaban kalau sudah selesai
ai_poll() {
  local ans rc=0
  (( AI_BUSY )) || return
  [[ -e $SW_TMP/ai.ans ]] || return
  wait "$AI_PID" 2>/dev/null || rc=1
  ans=$(< "$SW_TMP/ai.ans"); rm -f "$SW_TMP/ai.ans"
  AI_BUSY=0; AI_PID=''
  if (( rc )); then ai_add error "$ans"; else ai_add assistant "$ans"; fi
}

# ai_key kunci_mentah: tombol saat menu Tanya AI terbuka. Status 1 = bukan tombol teks.
ai_key() {
  local k=$1
  case $k in
    '') return 0 ;;
    "$ESC[A"*|"$ESC"OA*|"$ESC[B"*|"$ESC"OB*) return 1 ;;
    "$ESC") AI_INPUT=''; DIRTY=1 ;;
    "$ESC"*) ;;
    $'\n'*|$'\r'*) ai_send ;;
    $'\177'*|$'\b'*) AI_INPUT=${AI_INPUT%?}; DIRTY=1 ;;
    *)
      k=${k//[$'\001'-$'\037'$'\177']/}
      (( ${#AI_INPUT} + ${#k} <= AI_MAX_INPUT )) && AI_INPUT+=$k
      DIRTY=1 ;;
  esac
  return 0
}

# wrap_text teks lebar -> array WR
wrap_text() {
  local w=$2 ln cur word words
  WR=()
  while IFS= read -r ln; do
    cur=''
    read -ra words <<< "$ln"
    for word in "${words[@]}"; do
      while (( ${#word} > w )); do
        [[ -n $cur ]] && { WR+=("$cur"); cur=''; }
        WR+=("${word:0:w}"); word=${word:w}
      done
      if [[ -z $cur ]]; then cur=$word
      elif (( ${#cur} + 1 + ${#word} <= w )); then cur+=" $word"
      else WR+=("$cur"); cur=$word; fi
    done
    WR+=("$cur")
  done <<< "$1"
}

# ai_rewrap: susun ulang baris percakapan sesuai lebar panel (hanya saat berubah)
ai_rewrap() {
  local i n=${#AI_TEXT[@]} w=$(( IW - 4 )) l first col tag t
  (( AI_WRAP_N == n && AI_WRAP_W == w )) && return
  AI_WRAP=()
  for (( i = 0; i < n; i++ )); do
    case ${AI_ROLE[i]} in
      user) col=$C_L; tag="${C_P}› " ;;
      error) col=$C_WARN; tag="${C_WARN}! " ;;
      *) col=$C_W; tag="${C_OK}● " ;;
    esac
    t=${AI_TEXT[i]}; t=${t//\*\*/}; t=${t//\`/}
    wrap_text "$t" "$w"; first=1
    for l in "${WR[@]}"; do
      if (( first )); then AI_WRAP+=("$tag$col$l"); first=0
      else AI_WRAP+=("  $col$l"); fi
    done
    AI_WRAP+=('')
  done
  AI_WRAP_N=$n; AI_WRAP_W=$w
}

view_ai() {
  local box=$(( VH - 3 )) area i n start shown cur='' w=$(( IW - 6 )) txt pad hr
  area=$box
  if (( ${#AI_TEXT[@]} == 0 )); then
    LINES[0]="$BOLD${C_W}Tanya apa saja soal laptop ini"
    LINES[1]="${C_DIM}Pertanyaanmu dikirim ke AI bersama data laptop saat ini,"
    LINES[2]="${C_DIM}jadi sarannya sesuai kondisi laptopmu."
    LINES[4]="${C_DIM}Contoh:"
    LINES[5]="  ${C_L}Kenapa laptopku terasa lambat?"
    LINES[6]="  ${C_L}Memoriku aman tidak? Apa yang harus kututup?"
    LINES[7]="  ${C_L}Bagaimana cara merawat bateraiku?"
    if (( AI_READY )); then LINES[9]="${C_OK}● ${C_DIM}Siap. Model: ${AI_MODEL:0:IW - 18}"
    else
      LINES[9]="${C_WARN}● ${C_W}API key belum diisi."
      LINES[10]="  ${C_DIM}Isi dulu: export SYSWATCH_AI_KEY=\"key-kamu\" (lihat README)"
    fi
  else
    ai_rewrap
    n=${#AI_WRAP[@]}
    (( AI_BUSY )) && area=$(( area - 1 ))
    start=$(( n > area ? n - area : 0 ))
    for (( i = 0; i < area && start + i < n; i++ )); do LINES[i]=${AI_WRAP[start + i]}; done
    if (( AI_BUSY )); then LINES[area]="${C_P}${SPIN[(TICK / 2) % 10]} ${C_DIM}AI sedang berpikir…"; fi
  fi
  # kotak input
  txt=$AI_INPUT
  (( ${#txt} > w - 1 )) && txt="…${txt:${#txt} - w + 2}"
  if (( ! ANIM || (TICK / 10) % 2 == 0 )); then cur="${C_W}▌"; else cur=' '; fi
  rep ' ' $(( w - ${#txt} - 1 )); pad=$RET
  rep '─' $(( IW - 2 )); hr=$RET
  LINES[box]="${C_P}╭${hr}╮"
  if [[ -z $AI_INPUT ]]; then
    rep ' ' $(( w - 28 ))
    LINES[box + 1]="${C_P}│ ${C_L}› $cur${C_DIM}Ketik pertanyaan, lalu Enter${RET}${C_P}│"
  else
    LINES[box + 1]="${C_P}│ ${C_L}› ${C_W}$txt$cur$pad ${C_P}│"
  fi
  LINES[box + 2]="${C_P}╰${hr}╯"
}

# ai_ask pertanyaan: mode sekali jalan (syswatch ask "..."), tanpa UI
ai_ask() {
  ai_config
  if (( ! AI_READY )); then
    echo 'syswatch: API key belum diisi. Jalankan: export SYSWATCH_AI_KEY="key-kamu"' >&2; return 1
  fi
  AI_ROLE=(user); AI_TEXT=("$1")
  ai_request "$SW_TMP/ai.ans"; local rc=$?
  cat "$SW_TMP/ai.ans"
  return "$rc"
}
