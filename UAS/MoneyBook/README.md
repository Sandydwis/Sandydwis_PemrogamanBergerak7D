
# MoneyBook Personal

<p align="center">
  <img src="assets/branding/moneybook_logo.png" width="140" alt="Logo MoneyBook">
</p>

MoneyBook Personal merupakan aplikasi pencatatan keuangan pribadi berbasis Flutter dan Laravel yang membantu pengguna mengelola pemasukan, pengeluaran, dompet, anggaran, tabungan, serta memindai nota belanja menggunakan teknologi OCR.

## Identitas Pengembang

| Keterangan | Data |
|---|---|
| Nama | Sandy Dwi Setianto |
| NIM | 2305101093 |
| Kelas | 7D |
| Mata Kuliah | Pemrograman Bergerak |
| Program Studi | Teknik Informatika |
| Universitas | Universitas PGRI Madiun |
| Tahun | 2026 |

## Fitur Utama

- Dashboard keuangan pribadi.
- Pencatatan pemasukan dan pengeluaran.
- Perhitungan saldo dan cash flow.
- Pengelolaan dompet.
- Riwayat dan pencarian transaksi.
- Filter transaksi berdasarkan periode.
- Edit dan hapus transaksi.
- Pemindaian nota melalui kamera atau galeri.
- Optical Character Recognition (OCR) menggunakan Google ML Kit.
- Deteksi nama toko, alamat, tanggal, nominal, dan daftar barang.
- Anggaran bulanan.
- Target tabungan.
- Rekap transaksi berdasarkan kategori.
- Ekspor laporan PDF, Excel, dan CSV.
- Impor mutasi dan notifikasi pembayaran.
- Registrasi dan login menggunakan email.
- Verifikasi email dan pengaturan ulang kata sandi.
- Login menggunakan akun Google.
- Mode tanpa akun.
- Penyimpanan lokal dan sinkronisasi transaksi ke Laravel API.

## Teknologi yang Digunakan

| Komponen | Teknologi |
|---|---|
| Frontend | Flutter dan Dart |
| Integrasi Android | Kotlin |
| Backend | Laravel 13 |
| Database lokal | SQLite |
| Autentikasi API | Laravel Sanctum |
| Scanner | Google ML Kit Text Recognition |
| Autentikasi Google | Google Sign-In |
| IDE | Android Studio |
| Version Control | Git dan GitHub |

## Struktur Proyek

```text
MoneyBook/
├── android/
├── assets/
├── backend/
│   ├── app/
│   ├── config/
│   ├── database/
│   ├── routes/
│   ├── .env.example
│   └── artisan
├── docs/
├── lib/
│   ├── data/
│   ├── domain/
│   ├── l10n/
│   ├── presentation/
│   ├── app.dart
│   └── main.dart
├── test/
├── web/
├── pubspec.yaml
└── README.md
```

## 1. Persyaratan Instalasi

Pastikan perangkat komputer telah memiliki:

- Git.
- Flutter SDK.
- Dart sesuai versi pada pubspec.yaml.
- Android Studio.
- Android SDK.
- JDK 17.
- PHP 8.3 atau lebih tinggi.
- Composer.
- Ekstensi PHP PDO SQLite.
- Emulator Android atau smartphone Android.
- Koneksi internet untuk pengunduhan dependensi dan Google Sign-In.

## 2. Mengunduh Proyek

Clone repository GitHub MoneyBook menggunakan alamat repository yang tersedia.

```bash
git clone URL_REPOSITORY_GITHUB
```

Masuk ke folder proyek MoneyBook yang memiliki file pubspec.yaml.

Buka folder tersebut melalui Android Studio.

## 3. Instalasi Flutter

Buka terminal pada folder MoneyBook.

```bash
flutter doctor
```

Pastikan kebutuhan pengembangan Android telah terpasang.

Kemudian jalankan:

```bash
flutter pub get
```

Perintah tersebut digunakan untuk menginstal seluruh dependensi Flutter.

## 4. Instalasi Backend Laravel

Buka terminal baru dan masuk ke folder backend.

```powershell
cd backend
composer install
```

Apabila Composer melaporkan bahwa dependensi Google belum tersedia pada lockfile, jalankan:

```powershell
composer update google/apiclient --with-all-dependencies
```

Buat file konfigurasi Laravel apabila belum tersedia.

```powershell
if (!(Test-Path .env)) {
    Copy-Item .env.example .env
    php artisan key:generate
}
```

Jangan mengganti file .env apabila sebelumnya sudah dikonfigurasi.

## 5. Konfigurasi Database

MoneyBook menggunakan SQLite untuk penyimpanan lokal dan dapat menggunakan SQLite pada backend pengembangan.

Pastikan konfigurasi backend menggunakan database yang sesuai.

Contoh pada file backend/.env:

```env
DB_CONNECTION=sqlite
```

Buat file database jika belum tersedia.

```powershell
if (!(Test-Path database/database.sqlite)) {
    New-Item -ItemType File database/database.sqlite
}
```

Jalankan migrasi:

```powershell
php artisan migrate
```

Untuk instalasi yang sudah memiliki data, lakukan backup sebelum migrasi.

Jangan menggunakan migrate:fresh apabila data lama masih diperlukan.

## 6. Konfigurasi Google Sign-In

Login menggunakan Google membutuhkan konfigurasi OAuth.

Pada Google Cloud Console:

1. Buat atau pilih project Google yang digunakan.
2. Konfigurasi OAuth consent screen.
3. Buat OAuth Client ID untuk Android.
4. Gunakan package name berikut:

   id.ac.moneybook.moneybook_personal

5. Masukkan SHA-1 dari signing certificate aplikasi Android.
6. Buat OAuth Client ID bertipe Web Application.
7. Simpan Web Client ID untuk konfigurasi Flutter dan backend.

Untuk melihat SHA-1, jalankan dari folder MoneyBook:

```powershell
cd android
.\gradlew signingReport
cd ..
```

Masukkan Web Client ID ke file backend/.env:

```env
GOOGLE_CLIENT_ID=YOUR_WEB_CLIENT_ID
```

Ganti YOUR_WEB_CLIENT_ID dengan Web Client ID yang valid.

Gunakan konfigurasi Google yang sama pada Flutter dan Laravel.

Setelah konfigurasi berubah, jalankan dari folder backend:

```powershell
php artisan config:clear
```

Panduan autentikasi tambahan tersedia pada:

[docs/AUTENTIKASI.md](docs/AUTENTIKASI.md)

## 7. Konfigurasi Verifikasi Email

Untuk menggunakan verifikasi email dan fitur lupa kata sandi, konfigurasi layanan SMTP pada file backend/.env sesuai penyedia email yang digunakan.

Jangan memasukkan password SMTP, App Password, atau kredensial rahasia ke repository GitHub.

Lihat panduan autentikasi untuk konfigurasi lebih lanjut.

## 8. Menjalankan Backend

Buka Terminal 1:

```powershell
cd backend
php artisan serve --host=127.0.0.1 --port=8000
```

Backend berjalan pada:

http://127.0.0.1:8000

Biarkan terminal backend tetap berjalan selama aplikasi digunakan.

## 9. Menjalankan Aplikasi Android

Buka Android Studio.

1. Buka Device Manager.
2. Buat atau jalankan emulator Android.
3. Pilih perangkat Android pada toolbar.
4. Buka menu Run > Edit Configurations.
5. Pilih konfigurasi main.dart.
6. Isi Additional run args:

```text
--dart-define=MONEYBOOK_GOOGLE_CLIENT_ID=YOUR_WEB_CLIENT_ID --dart-define=MONEYBOOK_API_URL=http://10.0.2.2:8000/api
```

7. Ganti YOUR_WEB_CLIENT_ID dengan Client ID yang sesuai.
8. Klik Apply dan OK.
9. Klik tombol Run.
10. Tunggu sampai aplikasi MoneyBook terbuka.

Konfigurasi Run Android Studio dapat digunakan kembali tanpa memasukkan Client ID setiap kali membuka proyek.

### Alternatif melalui Terminal 2

Dari folder MoneyBook:

```powershell
$webClientId = Read-Host "Masukkan Web Client ID"

flutter run --dart-define="MONEYBOOK_GOOGLE_CLIENT_ID=$webClientId" --dart-define="MONEYBOOK_API_URL=http://10.0.2.2:8000/api"
```

Alamat 10.0.2.2 digunakan oleh emulator Android Studio untuk mengakses backend pada komputer host.

Untuk smartphone fisik, gunakan alamat IP LAN komputer dan jalankan backend agar dapat diakses melalui jaringan lokal yang sesuai.

Untuk penggunaan produksi, gunakan backend HTTPS yang telah di-deploy.

## 10. Cara Menggunakan MoneyBook

### Registrasi Akun

1. Buka aplikasi MoneyBook.
2. Pilih menu Daftar.
3. Isi informasi akun.
4. Lakukan verifikasi email jika diperlukan.
5. Login menggunakan akun yang telah dibuat.

### Login Google

1. Pilih Masuk dengan Google.
2. Pilih akun Google.
3. Selesaikan proses autentikasi.
4. Pengguna akan masuk ke aplikasi apabila autentikasi berhasil.

### Mode Tanpa Akun

Pilih Lanjut tanpa akun untuk menggunakan fitur pencatatan keuangan secara lokal tanpa autentikasi.

### Mencatat Pemasukan

1. Buka fitur tambah transaksi.
2. Pilih jenis transaksi Pemasukan.
3. Masukkan nominal.
4. Pilih kategori dan dompet.
5. Tentukan tanggal.
6. Simpan transaksi.

### Mencatat Pengeluaran

1. Buka fitur tambah transaksi.
2. Pilih jenis transaksi Pengeluaran.
3. Masukkan nominal.
4. Pilih kategori dan dompet.
5. Tambahkan catatan apabila diperlukan.
6. Simpan transaksi.

### Pemindaian Nota Belanja

1. Buka menu Scan Nota.
2. Pilih kamera atau galeri.
3. Ambil atau pilih foto nota.
4. Tunggu proses OCR.
5. Periksa nama toko, alamat, tanggal, nominal, dan item apabila tersedia.
6. Koreksi data yang belum tepat.
7. Pilih dompet dan kategori pengeluaran.
8. Simpan transaksi setelah data sesuai dengan nota.

Gunakan foto dengan pencahayaan cukup, posisi lurus, dan resolusi yang baik.

### Riwayat Transaksi

1. Buka menu Riwayat.
2. Gunakan pencarian atau filter periode.
3. Pilih transaksi untuk melihat detail.
4. Edit atau hapus transaksi apabila diperlukan.

### Pengelolaan Dompet

Gunakan fitur Dompet untuk mengelola sumber dana serta memeriksa saldo dan transaksi pada masing-masing dompet.

### Anggaran dan Tabungan

Pengguna dapat mengatur anggaran bulanan dan membuat target tabungan sesuai kebutuhan keuangannya.

### Ekspor Laporan

1. Buka fitur laporan atau rekap transaksi.
2. Tentukan periode laporan.
3. Pilih format PDF, Excel, atau CSV.
4. Simpan file laporan ke perangkat.

### Impor Notifikasi Pembayaran

1. Buka fitur impor notifikasi.
2. Berikan izin akses notifikasi apabila diperlukan.
3. Pilih aplikasi pembayaran yang didukung.
4. Periksa draf transaksi yang terdeteksi.
5. Konfirmasi sebelum menyimpan transaksi.

### Sinkronisasi Data

Transaksi disimpan secara lokal dan dapat disinkronisasikan ke backend untuk akun yang memenuhi persyaratan autentikasi.

Backend harus aktif agar sinkronisasi dapat berjalan.

Sinkronisasi yang tersedia saat ini berfokus pada pengiriman perubahan transaksi ke server, bukan pemulihan seluruh data lintas perangkat.

## 11. Pengujian Aplikasi

Jalankan pengujian Flutter:

```powershell
flutter analyze
flutter test
```

Hasil pengujian terakhir pada 27 Desember 2026:

| Pengujian | Hasil |
|---|---|
| Flutter Analyze | No issues found |
| Flutter Test | 84 dari 84 test lulus |
| Build Android | Berhasil |
| Login Google di emulator | Berhasil |

### Pengujian OCR Struk Cetak

| Komponen | Hasil |
|---|---|
| Nama toko | INDOMARET |
| Nominal | Rp33.900 |
| Tanggal | 14 September 2016 |
| Alamat | Terdeteksi sebagian |

### Pengujian OCR Nota Tulisan Tangan

| Komponen | Hasil |
|---|---|
| Nama toko | REZKIE JAYA |
| Alamat | Terdeteksi |
| Nominal | Membutuhkan pengisian manual pada contoh nota |
| Tanggal | Tidak tercantum pada contoh nota |

Pengujian backend dapat dijalankan dengan:

```powershell
cd backend
php artisan test
```

Hasil pengujian backend perlu diperiksa secara terpisah.

## 12. Keterbatasan Aplikasi

- Akurasi OCR bergantung pada kualitas foto.
- Tulisan tangan yang kurang jelas mungkin tidak terbaca secara lengkap.
- Pengguna harus memeriksa nominal hasil OCR sebelum menyimpan transaksi.
- Fitur scanner utama menggunakan integrasi native Android.
- Login Google memerlukan konfigurasi OAuth yang valid.
- Sinkronisasi memerlukan koneksi ke backend.
- Pemulihan penuh data lintas perangkat belum tersedia.

## 13. Troubleshooting

### Google Sign-In belum dikonfigurasi pada build ini

Pastikan Additional run args telah berisi MONEYBOOK_GOOGLE_CLIENT_ID dan MONEYBOOK_API_URL.

Jalankan aplikasi melalui konfigurasi Run Android Studio yang benar.

### Backend tidak dapat diakses

Pastikan php artisan serve masih berjalan pada port 8000.

Pastikan emulator menggunakan URL:

http://10.0.2.2:8000/api

### Nominal nota tidak terbaca

Gunakan foto yang lebih jelas atau masukkan nominal secara manual sesuai nota.

### Dependensi belum tersedia

Jalankan:

```powershell
flutter pub get
```

Untuk backend:

```powershell
composer install
```

## 14. Dokumentasi Tambahan

- [Panduan autentikasi](docs/AUTENTIKASI.md)
- [Panduan pengujian](docs/PENGUJIAN.md)
- [Catatan perubahan](docs/CHANGELOG.md)
- [Panduan GitHub](docs/GITHUB.md)
- [Screenshot aplikasi](docs/screenshots/README.md)

## 15. Keamanan

Jangan mengunggah file .env, database pengguna, password, access token, keystore, atau kredensial pribadi ke GitHub.

Gunakan file .env.example sebagai template konfigurasi.

## Penutup

MoneyBook Personal dikembangkan sebagai proyek mata kuliah Pemrograman Bergerak untuk membantu pengguna melakukan pencatatan dan pengelolaan keuangan pribadi secara praktis, terstruktur, dan mudah digunakan.
wa
## Tampilan Aplikasi MoneyBook Personal

| Beranda | Riwayat Transaksi |
| :---: | :---: |
| <img src="docs/screenshots/01-beranda.png" width="270"> | <img src="docs/screenshots/02-riwayat.png" width="270"> |

| Scan Nota | Konfirmasi Hasil Scan |
| :---: | :---: |
| <img src="docs/screenshots/03-scan-nota.png" width="270"> | <img src="docs/screenshots/04-konfirmasi-nota.png" width="270"> |

| Rekap Keuangan | Tambah Transaksi Manual |
| :---: | :---: |
| <img src="docs/screenshots/05-rekap.png" width="270"> | <img src="docs/screenshots/06-form-manual.png" width="270"> |

| Anggaran Bulanan | Profil Pengguna |
| :---: | :---: |
| <img src="docs/screenshots/07-anggaran.png" width="270"> | <img src="docs/screenshots/08-profil.png" width="270"> |

| Pilihan Menu | Sembunyikan Saldo |
| :---: | :---: |
| <img src="docs/screenshots/09-dropdown.png" width="270"> | <img src="docs/screenshots/10-saldo-tersembunyi.png" width="270"> |

| Detail Transaksi | Daftar Dompet |
| :---: | :---: |
| <img src="docs/screenshots/11-detail-transaksi.png" width="270"> | <img src="docs/screenshots/12-daftar-dompet.png" width="270"> |

| Asisten Keuangan | Impor Mutasi |
| :---: | :---: |
| <img src="docs/screenshots/13-asisten-keuangan.png" width="270"> | <img src="docs/screenshots/14-impor-mutasi.png" width="270"> |
