# Syswatch (boy - fiki)

Pemantau kesehatan laptop yang interaktif di terminal, ditulis murni dengan shell script (bash).
Tugas Praktikum Sistem Operasi.

Menampilkan CPU, memori, penyimpanan, baterai, info sistem, dan skor kesehatan,
dengan tema ungu-putih, warna status hijau/kuning/merah, dan animasi.

## Menjalankan

```bash
chmod +x syswatch
./syswatch
```

| OS | Cara |
| --- | --- |
| Linux / Ubuntu | langsung `./syswatch` |
| macOS | langsung `./syswatch` (jalan di bash 3.2 bawaan) |
| Windows | buka WSL (Ubuntu), lalu `./syswatch` |

Ukuran terminal minimal 78x22. Banner besar muncul di dashboard kalau tinggi terminal 35 baris atau lebih.

## Tombol

| Tombol | Fungsi |
| --- | --- |
| `↑` `↓` atau `j` `k` | pindah menu, tampilan langsung berganti |
| `1` sampai `7` | lompat ke menu |
| `a` | animasi on/off |
| `q` | keluar |

## Opsi

| Opsi | Fungsi |
| --- | --- |
| `--no-anim` | matikan animasi (terminal lambat) |
| `--no-boot` | lewati layar pembuka |
| `--once` | cetak ringkasan sekali, tanpa UI |
| `--demo` | data simulasi, untuk presentasi |

## Pemantau latar (notifikasi)

Proses kecil yang terus berjalan walau dashboard ditutup. Kalau ada masalah, muncul
notifikasi sistem dan dicatat ke `~/.syswatch/alerts.log`.

```bash
./syswatch monitor start    # nyalakan
./syswatch monitor status   # status + 5 peringatan terakhir
./syswatch monitor test     # kirim notifikasi uji
./syswatch monitor log      # semua peringatan
./syswatch monitor stop     # matikan
```

| Peringatan | Muncul saat | Ubah batas dengan |
| --- | --- | --- |
| CPU bekerja berat | CPU 90% ke atas selama ~30 detik | `SYSWATCH_CPU_MAX` |
| Memori hampir penuh | memori 90% ke atas | `SYSWATCH_MEM_MAX` |
| Penyimpanan hampir penuh | salah satu disk 92% ke atas | `SYSWATCH_DISK_MAX` |
| Suhu tinggi | 85°C ke atas | `SYSWATCH_TEMP_MAX` |
| Baterai hampir habis | 15% ke bawah dan tidak dicas | `SYSWATCH_BAT_MIN` |

- Peringatan yang sama baru diulang setelah 15 menit (`SYSWATCH_COOLDOWN`, dalam detik).
- Notifikasi: Notification Center di macOS, `notify-send` di Linux, balon Windows di WSL.
  Kalau tidak ada yang tersedia, peringatan hanya masuk log.
- Pemantau tidak otomatis menyala saat laptop dinyalakan ulang.

## Tanya AI

Menu ke-7. Ketik pertanyaan di kotak bawah lalu Enter. Pertanyaan dikirim ke AI bersama
data laptop saat itu (OS, CPU, memori, disk, baterai, suhu, skor kesehatan, dan nama
proses terberat), jadi jawabannya sesuai kondisi laptopmu.

Bisa juga langsung dari terminal:

```bash
./syswatch ask "kenapa laptopku lambat?"
```

Butuh `curl` dan API key. Bawaan memakai Gemini (key gratis dari Google AI Studio):

```bash
export SYSWATCH_AI_KEY="key-kamu"
./syswatch
```

Supaya tidak perlu `export` tiap kali, simpan di `~/.syswatch/config`:

```
SYSWATCH_AI_KEY=key-kamu
```

Layanan lain yang memakai format OpenAI (chat completions) juga bisa:

| Variabel | Isi | Bawaan |
| --- | --- | --- |
| `SYSWATCH_AI_KEY` | API key | kosong |
| `SYSWATCH_AI_URL` | alamat endpoint chat completions | endpoint Gemini |
| `SYSWATCH_AI_MODEL` | nama model | `gemini-3.8-flash` |

Contoh Ollama lokal (tanpa key, tanpa internet):

```bash
export SYSWATCH_AI_URL="http://localhost:11434/v1/chat/completions"
export SYSWATCH_AI_MODEL="llama3.2"
```

Catatan: data laptop di atas dikirim ke penyedia AI yang kamu pilih. Jangan simpan API key di repo.

## Animasi

- Layar pembuka: banner berkilau dan pemindaian komponen dengan spinner.
- Bar terisi halus dan angka besar menghitung naik saat pindah menu.
- Sparkline dan grafik braille riwayat CPU/memori.
- Equalizer per-core.
- Waffle grid penyimpanan (1 kotak = 1%).
- Ikon baterai dengan kilau mengalir saat mengisi daya.
- Garis detak (ECG) pada skor kesehatan: makin berat CPU, makin cepat.
- Sorotan menu meluncur dan isi panel muncul baris demi baris.
- Warna status: hijau aman, kuning waspada, merah kritis. Ungu-putih hanya untuk tampilan (banner, menu, grafik).

## Struktur

```
syswatch              titik masuk: opsi, start sampler, loop utama
lib/core.sh           tema warna, terminal, input tombol, helper
lib/banner.sh         banner + efek kilau
lib/widgets.sh        bar, sparkline, braille, equalizer, waffle, baterai, ECG, angka besar
lib/views.sh          isi tiap menu
lib/ui.sh             tata letak, menu, skor kesehatan, loop render
lib/boot.sh           layar pembuka
lib/monitor.sh        pemantau latar + notifikasi
lib/ai.sh             menu Tanya AI: kirim pertanyaan + data laptop ke API
lib/sampler/common.sh proses latar pengambil data
lib/sampler/linux.sh  Linux dan WSL (/proc, /sys)
lib/sampler/macos.sh  macOS (sysctl, vm_stat, top, pmset)
lib/sampler/demo.sh   data simulasi
assets/banner.*       teks banner dan peta warnanya
tests/smoke.sh        uji cepat
```

## Cara kerja singkat

1. **Sampler** berjalan sebagai proses latar. Tiap ~1 detik ia membaca data sistem lalu menulisnya ke file sementara.
2. **Loop utama** berjalan sekitar 20 frame per detik (10 di bash 3.2): baca tombol, muat data terbaru, geser nilai tampilan mendekati nilai asli (easing), lalu gambar.
3. Hanya baris yang berubah yang digambar ulang, supaya layar tidak berkedip.

## Skor kesehatan

Mulai dari 100, dikurangi penalti: CPU di atas 60%, memori di atas 70%, disk di atas 75%,
suhu di atas 75°C, kesehatan baterai di bawah 80%, dan baterai hampir habis.
80 ke atas Sehat, 55 ke atas Waspada, di bawah itu Kritis.

## Catatan

- Di macOS pemakaian per-core dan suhu tidak tersedia tanpa akses root, jadi diganti riwayat beban.
- Uji cepat: `tests/smoke.sh`
- Penjelasan lengkap cara kerja: [docs/CARA-KERJA.md](docs/CARA-KERJA.md)
