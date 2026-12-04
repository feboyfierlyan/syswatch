# Cara Kerja Syswatch

Panduan belajar untuk memahami kode Syswatch, dari gambaran besar sampai cara tiap angka didapat.

## 1. Gambaran besar

Syswatch terdiri dari **dua proses** yang berjalan bersamaan:

```
┌──────────────────────┐   tulis tiap ~1 detik   ┌───────────────────┐
│ SAMPLER (proses latar)│ ─────────────────────▶ │ file /tmp/…/data  │
│ baca /proc, /sys, dll │                         └─────────┬─────────┘
└──────────────────────┘                                    │ dibaca
                                                             ▼
                                              ┌──────────────────────────┐
                                              │ UI (proses utama)        │
                                              │ baca tombol → animasi →  │
                                              │ gambar layar, ~20x/detik │
                                              └──────────────────────────┘
```

Kenapa dipisah? Membaca data sistem bisa lambat (di macOS perintah `top` butuh 1 detik).
Kalau digabung, animasi dan tombol ikut macet. Dengan dipisah, UI tetap lancar.

Kedua proses berkomunikasi lewat **satu file sementara**. Ini bentuk sederhana dari
komunikasi antarproses (IPC).

## 2. Urutan saat `./syswatch` dijalankan

Semua ada di file `syswatch` (titik masuk):

1. Baca opsi (`--demo`, `--no-anim`, `--once`, dll).
2. Muat semua file di `lib/` dengan perintah `.` (source).
3. Buat folder sementara dengan `mktemp -d`.
4. Pasang `trap cleanup EXIT`: apa pun cara keluarnya, sampler dimatikan,
   terminal dipulihkan, folder sementara dihapus.
5. `sampler_run &` : jalankan sampler sebagai proses latar, simpan PID-nya di `SAMPLER_PID`.
6. `term_init` : masuk mode layar penuh.
7. `boot_run` : animasi pembuka.
8. `main_loop` : loop utama sampai tombol `q` ditekan.

## 3. Sampler: cara membaca hardware

Hal penting: **Syswatch tidak bicara langsung dengan sensor.** Yang bicara dengan
hardware adalah kernel sistem operasi. Kernel lalu menyediakan datanya dalam bentuk
file (Linux) atau perintah (macOS). Syswatch tinggal membacanya.

Pemilihan OS ada di `sampler_run` (`lib/sampler/common.sh`): `uname -s` menghasilkan
`Darwin` untuk macOS (pakai `macos.sh`), selain itu pakai `linux.sh`.
WSL dikenali dari kata `microsoft` di `/proc/version`.

### 3.1 Linux dan WSL (`lib/sampler/linux.sh`)

Di Linux, `/proc` dan `/sys` adalah **filesystem virtual**: isinya bukan file di disk,
melainkan data kernel yang dibuat saat dibaca.

| Data | Sumber | Fungsi | Asal datanya |
| --- | --- | --- | --- |
| Pemakaian CPU, per-core | `/proc/stat` | `lx_cpu` | Penghitung waktu milik kernel (bukan sensor) |
| Model dan jumlah core | `/proc/cpuinfo` | `plat_static` | Identitas CPU |
| Memori dan swap | `/proc/meminfo` | `lx_mem` | Catatan kernel soal pembagian RAM |
| Beban (load) | `/proc/loadavg` | `plat_sample` | Rata-rata antrean proses 1, 5, 15 menit |
| Lama menyala | `/proc/uptime` | `plat_sample` | Jam kernel |
| Baterai | `/sys/class/power_supply/BAT*/` | `lx_battery` | Chip pengukur baterai, lewat ACPI |
| Suhu | `/sys/class/thermal/thermal_zone*/temp` | `lx_temp` | Sensor suhu asli di CPU/motherboard |
| Penyimpanan | perintah `df -kP` | `sampler_disks` | Data filesystem |
| Nama OS | `/etc/os-release` | `plat_static` | File teks biasa |

**Cara menghitung persen CPU** (bagian paling sering ditanya):

`/proc/stat` tidak berisi persen. Isinya total waktu yang sudah dihabiskan CPU sejak
menyala, dibagi per jenis: user, nice, system, idle, iowait, irq, softirq, steal.

```
cpu  4705 150 1120 16250 520 0 30 0
```

Angka itu terus naik, jadi harus dibaca **dua kali** lalu dihitung selisihnya:

```
total  = jumlah semua kolom
idle   = idle + iowait
dt     = total sekarang − total sebelumnya
di     = idle sekarang  − idle sebelumnya
persen = 100 × (dt − di) / dt
```

Contoh: dalam 1 detik total naik 400 dan idle naik 300. Berarti CPU sibuk
(400 − 300) / 400 = 25%.

Baris `cpu` (tanpa angka) adalah gabungan semua core. Baris `cpu0`, `cpu1`, … adalah
tiap core, dipakai untuk equalizer per-core. Nilai sebelumnya disimpan di array
`LX_PT` dan `LX_PI`.

**Memori:** `terpakai = MemTotal − MemAvailable`. Dipakai `MemAvailable`, bukan
`MemFree`, karena Linux memakai RAM kosong untuk cache yang bisa dilepas kapan saja.
Kalau pakai `MemFree`, RAM terlihat hampir penuh padahal tidak.

**Baterai:**
- `capacity` : persen isi.
- `status` : Charging / Discharging / Full.
- Kesehatan = `energy_full ÷ energy_full_design × 100`, yaitu kapasitas penuh sekarang
  dibanding kapasitas saat baru.
- `cycle_count` : jumlah siklus isi ulang.

**Suhu:** tiap `thermal_zone` berisi suhu dalam seperseribu derajat (`45000` = 45°C).
Syswatch mengambil zona yang paling panas. Kalau tidak ada yang terbaca (umum di WSL
dan mesin virtual), suhu disembunyikan.

### 3.2 macOS (`lib/sampler/macos.sh`)

macOS tidak punya `/proc`, jadi dipakai perintah bawaan lalu teks keluarannya dipotong.

| Data | Perintah | Fungsi |
| --- | --- | --- |
| Model CPU, jumlah core, total RAM | `sysctl -n machdep.cpu.brand_string`, `hw.ncpu`, `hw.memsize` | `plat_static` |
| Pemakaian CPU | `top -l 2 -n 0 -s 1` | `mac_cpu` |
| Memori | `vm_stat` | `mac_mem` |
| Swap | `sysctl -n vm.swapusage` | `mac_mem` |
| Beban | `sysctl -n vm.loadavg` | `plat_sample` |
| Lama menyala | `sysctl -n kern.boottime` | `plat_static`, `plat_sample` |
| Baterai (persen, status, sisa waktu) | `pmset -g batt` | `mac_battery` |
| Kesehatan dan siklus baterai | `system_profiler SPPowerDataType` | `plat_static` |
| Penyimpanan | `df -kP` | `sampler_disks` |
| Nama OS | `sw_vers` | `plat_static` |

- **CPU:** `top` diminta dua sampel berjarak 1 detik. Sampel kedua yang dipakai, lalu
  `CPU = 100 − idle`. Sampel pertama tidak dipakai karena itu rata-rata sejak menyala.
- **Memori:** `vm_stat` memberi jumlah *halaman* (page).
  `terpakai = (active + wired + compressor) × ukuran halaman`.
- **Lama menyala:** waktu sekarang (`date +%s`) dikurangi waktu boot.
- **Tidak tersedia di macOS:** suhu dan pemakaian per-core, karena butuh akses root.
  Sebagai gantinya tampilan CPU menunjukkan riwayat beban.

### 3.3 Mode demo (`lib/sampler/demo.sh`)

Menghasilkan angka simulasi yang naik-turun. Berguna untuk presentasi, atau mencoba
tampilan baterai di komputer tanpa baterai.

### 3.4 Cara data dikirim ke UI

Semua hasil disimpan di variabel berawalan `S_` (misalnya `S_CPU`, `S_MEM`, `S_BAT`).
Fungsi `sampler_emit` menuliskannya ke file:

```bash
for v in ${!S_*}; do printf '%s=%q\n' "$v" "${!v}"; done > "$DATA_FILE.tmp" \
  && mv -f "$DATA_FILE.tmp" "$DATA_FILE"
```

- `${!S_*}` : semua nama variabel berawalan `S_`.
- `%q` : menulis nilai dengan aman walau ada spasi atau tanda kutip.
- Ditulis ke file `.tmp` dulu lalu di-`mv`. Karena `mv` terjadi sekaligus (atomik),
  UI tidak pernah membaca file yang baru setengah tertulis.

Yang jarang berubah (disk, baterai, suhu) hanya dibaca tiap 5 putaran supaya ringan.
Sampler berhenti sendiri kalau proses utama sudah mati (`kill -0 "$MAIN_PID"`).

## 4. UI: loop utama (`lib/ui.sh`)

`main_loop` mengulang 5 langkah ini terus-menerus:

```
1. read_key   baca tombol (tunggu paling lama satu frame)
2. set_view   kalau tombol ↑/↓/angka: ganti menu saat itu juga
3. data_load  muat file data dari sampler
4. animate    geser nilai tampilan mendekati nilai asli
5. render     gambar ke layar
```

**Baca tombol** (`read_key` di `lib/core.sh`): `read -rsn1 -t 0.045` membaca 1 karakter
dengan batas waktu 45 ms. Batas waktu inilah yang menjadi jeda antar-frame. Tombol
panah dikirim terminal sebagai 3 karakter (`ESC [ A` untuk atas, `ESC [ B` untuk bawah).

**Menu langsung berganti** (`set_view`): tidak ada langkah "tekan Enter". Begitu `VIEW`
berubah, frame berikutnya langsung menggambar tampilan baru.

**Muat data** (`data_load`): file data di-`source`, jadi semua variabel `S_` langsung
terisi. Di sini juga riwayat CPU/RAM disimpan ke array `H_CPU` dan `H_MEM` (untuk
grafik), dan skor kesehatan dihitung.

**Animasi** (`animate` dan `approach`): tiap angka punya dua nilai, yaitu nilai asli
(`S_CPU`) dan nilai yang ditampilkan (`D_CPU`). Tiap frame, nilai tampilan digeser
sebagian dari selisihnya. Hasilnya gerakan cepat di awal lalu melambat (easing).
Saat pindah menu, `D_*` di-nol-kan sehingga bar dan angka naik lagi dari 0.

**Gambar** (`render`): seluruh layar disusun dulu di variabel `OUT`, lalu dicetak
sekali dengan `printf`. Tiap baris dibandingkan dengan baris frame sebelumnya
(`PREV_L`, `PREV_S`), dan **hanya baris yang berubah yang digambar ulang**. Ini yang
membuat layar tidak berkedip.

## 5. Mengendalikan terminal (`lib/core.sh`)

Tampilan dibuat dengan **kode escape ANSI**, yaitu teks khusus berawalan `ESC`
(`\033`) yang dianggap terminal sebagai perintah:

| Kode | Arti |
| --- | --- |
| `\033[?1049h` / `l` | masuk / keluar layar alternatif (layar lama kembali utuh) |
| `\033[?25l` / `h` | sembunyikan / tampilkan kursor |
| `\033[baris;kolomH` | pindahkan kursor (fungsi `at`) |
| `\033[38;5;141m` | warna teks 256-warna (ungu) |
| `\033[48;5;93m` | warna latar (sorotan menu) |
| `\033[0m` | reset warna |

- `stty -echo` : tombol yang ditekan tidak ikut tercetak.
- `stty size` : ukuran terminal (baris dan kolom).
- `trap 'RESIZED=1' WINCH` : sinyal `SIGWINCH` dikirim saat jendela diubah ukurannya,
  lalu tata letak dihitung ulang.
- `trap cleanup EXIT` dan `trap 'exit 130' INT TERM HUP` : terminal selalu dipulihkan,
  termasuk saat Ctrl+C.

## 6. Tampilan dan widget

`lib/views.sh` berisi isi tiap menu (`view_overview`, `view_cpu`, `view_mem`,
`view_disk`, `view_bat`, `view_sys`). Tiap fungsi mengisi array `LINES`, satu elemen
per baris panel.

`lib/widgets.sh` berisi komponen gambar:

| Widget | Fungsi | Cara kerja |
| --- | --- | --- |
| Bar | `w_bar` | Blok penuh `█` ditambah blok pecahan `▏▎▍▌▋▊▉`, jadi halus sampai 1/8 karakter |
| Sparkline | `w_spark` | Tiap nilai jadi satu dari 8 tinggi `▁▂▃▄▅▆▇█` |
| Grafik braille | `w_braille` | Karakter braille punya 2×4 titik, jadi resolusinya 8 kali karakter biasa |
| Equalizer | `w_equalizer` | Satu batang vertikal per core |
| Waffle | `w_waffle` | Kotak 10×10, satu kotak = 1% |
| Baterai | `w_battery` | Kotak baterai, isinya memakai `w_bar` |
| Detak (ECG) | `w_ecg` | Pola garis yang digeser tiap frame, makin cepat saat CPU berat |
| Angka besar | `w_bignum` | Tiap digit disusun dari 3 baris blok |

Warna (`theme_init` di `lib/core.sh`): ungu-putih untuk tampilan (banner, menu, grafik),
sedangkan status memakai hijau = aman, kuning = waspada, merah = kritis
(ditentukan oleh `status_of`).

## 7. Skor kesehatan (`data_load` di `lib/ui.sh`)

Mulai dari 100, lalu dikurangi penalti:

| Kondisi | Penalti |
| --- | --- |
| CPU di atas 60% | (CPU − 60) ÷ 2 |
| Memori di atas 70% | (Memori − 70) × 0,8 |
| Disk di atas 75% | Disk − 75 |
| Suhu di atas 75°C | Suhu − 75 |
| Kesehatan baterai di bawah 80% | (80 − kesehatan) ÷ 2 |
| Baterai di bawah 15% dan tidak dicas | 10 |

Contoh: disk 94% dan memori 75% → penalti 19 + 4 = 23 → skor 77 (Waspada).
Saran yang ditampilkan diambil dari komponen dengan penalti terbesar.
Skor 80 ke atas = Sehat, 55 ke atas = Waspada, di bawah itu = Kritis.

## 8. Pemantau latar (`lib/monitor.sh`)

`syswatch monitor start` menjalankan `syswatch monitor run` dengan `nohup … &`, jadi
prosesnya tetap hidup setelah terminal ditutup (ini yang disebut daemon sederhana).

- PID-nya disimpan di `~/.syswatch/monitor.pid`. `monitor stop` membaca file itu lalu
  mengirim sinyal dengan `kill`. `kill -0 PID` dipakai untuk mengecek proses masih hidup
  tanpa mematikannya.
- `mon_run` mengulang: ambil data (memakai sampler yang sama dengan dashboard), cek
  dengan `mon_check`, lalu `sleep`.
- CPU harus tinggi 6 kali berturut-turut (sekitar 30 detik) baru dianggap masalah,
  supaya lonjakan sesaat tidak memicu peringatan.
- `mon_alert` menyimpan waktu peringatan terakhir tiap jenis. Peringatan yang sama
  tidak dikirim lagi sebelum masa jeda habis.
- `mon_notify` memilih cara notifikasi sesuai OS: `osascript` (macOS), `notify-send`
  (Linux), atau PowerShell (WSL), dan selalu menulis ke `alerts.log`.

## 9. Tanya AI (`lib/ai.sh`)

Alurnya:

```
ketik + Enter → ai_send → proses latar: ai_request → curl ke API
                                              │
              ai_poll (tiap frame) ◀── file jawaban
```

1. `ai_key` menangani tombol saat menu ini terbuka: huruf masuk ke `AI_INPUT`,
   Backspace menghapus, Enter mengirim. Hanya panah yang memindah menu.
2. `ai_context` menyusun teks kondisi laptop dari variabel `S_*` ditambah proses
   terberat dari `ps`.
3. `ai_request` menyusun JSON (`json_esc` meng-escape tanda kutip dan baris baru),
   lalu mengirimnya dengan `curl`. API key ditulis ke file konfigurasi curl sementara,
   bukan di argumen, supaya tidak terlihat di daftar proses.
4. `ai_extract` (awk) mengambil isi `"content"` dari JSON balasan dan mengubah escape
   seperti `\n` dan `\uXXXX` menjadi teks biasa.
5. Permintaan berjalan di proses latar, sama seperti sampler, supaya layar tidak macet
   selama menunggu. `ai_poll` mengecek tiap frame apakah file jawaban sudah ada.
6. `wrap_text` memotong jawaban per kata supaya pas dengan lebar panel.

## 10. Kompatibilitas

- **bash 3.2 (macOS):** `read -t` tidak menerima pecahan detik, jadi tombol dibaca
  dengan `dd` dan batas waktu diatur lewat `stty min 0 time 1` (0,1 detik). Mode ini
  aktif otomatis (`COMPAT=1`) dan berjalan sekitar 10 frame per detik.
- **Tanpa bilangan pecahan:** bash hanya mengenal bilangan bulat, jadi persen disimpan
  dikali 100 (`D_CPU=4250` artinya 42,50%).
- **Tanpa subshell di loop gambar:** fungsi mengembalikan hasil lewat variabel global
  `RET`, bukan `$(...)`, karena membuat proses baru ratusan kali per detik itu lambat.

## 11. Pertanyaan yang mungkin muncul

**Apakah ini membaca sensor langsung?**
Tidak. Kernel yang membaca hardware. Syswatch membaca data yang disediakan kernel di
`/proc` dan `/sys` (Linux) atau lewat perintah sistem (macOS).

**Kenapa perlu proses latar?**
Supaya pembacaan data yang lambat tidak membuat animasi dan tombol macet.

**Bagaimana dua proses itu bertukar data?**
Lewat file sementara yang ditulis secara atomik (tulis ke `.tmp`, lalu `mv`).

**Kenapa CPU harus dibaca dua kali?**
Karena `/proc/stat` berisi total waktu sejak menyala. Persen didapat dari selisih
dua bacaan.

**Apa yang terjadi kalau Ctrl+C?**
`trap` menjalankan `cleanup`: sampler dimatikan, terminal dipulihkan, file sementara
dihapus.

**Bagaimana aplikasinya bisa tetap jalan setelah terminal ditutup?**
`nohup` membuat proses mengabaikan sinyal `SIGHUP` yang dikirim saat terminal ditutup,
dan `&` menjalankannya di latar. PID disimpan ke file supaya bisa dihentikan nanti.

**AI-nya tahu kondisi laptop dari mana?**
Tiap pertanyaan dikirim bersama ringkasan data yang sudah dibaca sampler. AI tidak
mengakses laptop; ia hanya membaca teks yang dikirim Syswatch.

**Konsep Sistem Operasi apa yang dipakai?**
Proses dan proses latar, PID, sinyal (`trap`, `kill`), komunikasi antarproses lewat
file, filesystem virtual (`/proc`, `/sys`), manajemen memori (RAM, cache, swap),
penjadwalan CPU (waktu user/system/idle, load average), pengendalian terminal (TTY),
dan daemon (`nohup`, file PID).
