# EduQuest — Free Pascal + SDL3

Game edukasi 2D sederhana untuk tugas kelompok.

## Fitur saat ini
- Gerakan kiri/kanan (A/D atau tombol panah)
- Lompat dengan SPACE
- Koin untuk menambah skor
- 3 level dan kuis edukasi
- Kuis pilihan ganda dengan tombol 1, 2, 3
- Tampilan dibuat dari bentuk sederhana; tidak perlu gambar tambahan

## Prasyarat
1. Free Pascal Compiler (FPC).
2. SDL3 runtime/library.
3. Binding Pascal SDL3-for-Pascal, termasuk unit `SDL3.pas`.
4. Unit `SDL3_ttf.pas` dan library SDL3_ttf agar teks tampil.
5. Font yang ada di komputer. Source mencoba Arial Windows, lalu DejaVu Sans Linux.

Binding yang bisa digunakan:
https://github.com/PascalGameDevelopment/SDL3-for-Pascal

Tambahkan folder `units` dari binding ke folder proyek (atau ubah `{$UNITPATH 'units'}`), dan salin DLL SDL3 yang sesuai ke folder executable pada Windows. Untuk SDL_ttf, sertakan DLL SDL3_ttf yang sesuai juga.

## Kompilasi
Dari terminal di folder proyek (sesuaikan lokasi unit):
```bash
fpc -Fuunits -Fiunits EduQuest.pas
```
Di Windows, jalankan `EduQuest.exe` setelah DLL SDL3 dan SDL3_ttf tersedia di folder yang sama atau PATH.

## Kontrol
- A / D atau panah kiri/kanan: bergerak
- SPACE: lompat
- 1 / 2 / 3: menjawab kuis
- ENTER: mulai ulang setelah menang
- ESC: keluar

## Catatan penting
Source ini disusun untuk binding SDL3-for-Pascal. Nama fungsi/tipe bisa sedikit berbeda pada versi binding yang digunakan, jadi sesuaikan bila memakai versi lain. Belum diuji kompilasi di komputer kamu karena SDL3, binding Pascal, dan DLL runtime harus tersedia pada perangkatmu.

## Ide pengembangan untuk tugas
- Tambahkan musik latar dengan SDL3_mixer.
- Buat sprite karakter, animasi, dan efek suara.
- Rekam minimal 3 video: persiapan, proses coding, dan demo game.
- Untuk presentasi, jelaskan logika gerakan, collision koin, sistem skor, kuis, dan perpindahan level.
