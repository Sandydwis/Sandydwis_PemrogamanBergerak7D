# Pembaruan logo, ikon, dan privasi saldo MoneyBook

Paket ini menerapkan perubahan langsung ke folder MoneyBook yang sedang kamu gunakan.

## Perubahan

- Ikon mata menyembunyikan total saldo, pemasukan bulan ini, dan pengeluaran bulan ini dalam panel cokelat di Beranda.
- Nominal pada daftar dompet dan riwayat mengikuti perilaku versi yang sedang terpasang.
- Ikon pemasukan, pengeluaran, scan nota, anggaran, buku nota, profil, serta kategori target memakai bentuk Material Rounded yang lebih jelas dan konsisten. Latar ikon memakai garis tipis dan ukuran simbol yang lebih seimbang.
- Logo transparan memadukan dompet dan huruf M dengan warna emas. Area kosong di sekeliling dan di dalam logo menggunakan transparansi PNG.
- Logo tampil di Beranda, halaman masuk/daftar, dan ikon aplikasi Android. Ikon web ikut diperbarui pada proyek yang memiliki folder web.

## Cara memasang di Windows

1. Di terminal yang menjalankan Flutter, tekan **q** untuk menghentikan aplikasi debug.
2. Ekstrak ZIP di folder berikut. Folder hasil ekstrak perlu berada tepat di samping folder MoneyBook.

   ```text
   C:\Users\sandy\StudioProjects\Sandydwis_PemrogamanBergerak7D\UAS\Source Code\MoneyBook_Pembaruan_Logo_Ikon
   ```

   Pastikan `Terapkan-Pembaruan.ps1`, `files`, dan `BACA_DULU.md` berada langsung di dalam folder itu. Jika ada folder dengan nama yang sama di dalamnya, pindahkan isi folder bagian dalam satu tingkat ke atas.

3. Di terminal PowerShell Android Studio, masuk ke proyek.

   ```powershell
   cd "C:\Users\sandy\StudioProjects\Sandydwis_PemrogamanBergerak7D\UAS\Source Code\MoneyBook"
   ```

4. Jalankan pemasang berikut dalam satu baris.

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "..\MoneyBook_Pembaruan_Logo_Ikon\Terapkan-Pembaruan.ps1" -ProjectPath "."
   ```

5. Setelah muncul pesan pembaruan berhasil, jalankan perintah berikut satu per satu.

   ```powershell
   flutter pub get
   flutter run -d emulator-5554
   ```

   Gunakan ID emulator dari `flutter devices` jika ID di komputermu berubah.

6. Di Beranda, ketuk ikon mata. Ketiga nominal di panel cokelat harus menjadi titik-titik. Ketuk kembali untuk menampilkannya. Lihat juga ikon fitur, halaman masuk, dan ikon MoneyBook pada daftar aplikasi Android.

Skrip memeriksa fungsi panel saldo dan komponen ikon sebelum menulis. Skrip membuat cadangan file dalam folder `MoneyBook_Backups` di samping MoneyBook. Jika struktur proyek berbeda dan pemasang berhenti, kirim teks pesannya beserta file `lib/app.dart` dan `lib/presentation/palette.dart`.

## Cakupan verifikasi

Skrip pemasang diuji pada salinan source yang tersedia dan contoh struktur fungsi dari revisi terakhir. Pemeriksaan meliputi penyamaran tiga nominal panel, pengulangan pemasangan, penyimpanan aset logo, serta penolakan struktur yang tidak sesuai. Semua file Dart hasil uji berhasil diperiksa sintaksnya. Nama ikon dicocokkan dengan Flutter 3.47.9. Build Android pada source terbaru di komputermu perlu diverifikasi dengan `flutter run`.

## File logo

`Logo/MoneyBook_Logo_Transparan.png` adalah logo resolusi asli. Aset aplikasi berada di `files/assets/branding/moneybook_logo.png`. Versi ikon Android disiapkan untuk mdpi, hdpi, xhdpi, xxhdpi, dan xxxhdpi. Ikon launcher memakai nama resource tersendiri agar Android menggunakan logo baru.

Logo dibuat menggunakan pembuat gambar bawaan. Brief lengkap ada dalam `Logo/Brief_Logo.txt`.
