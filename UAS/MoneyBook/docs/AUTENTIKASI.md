# Konfigurasi autentikasi MoneyBook (Windows / Android Studio)

## A. Pastikan API bisa diakses

1. Jalankan Laravel dari folder `MoneyBook/backend`:
   `php artisan serve --host=0.0.0.0 --port=8000`.
2. Buka `http://localhost:8000/up` dari browser komputer; seharusnya HTTP 200.
3. Untuk Android Emulator: API URL `http://10.0.2.2:8000/api`. Untuk HP fisik: cek IP komputer melalui `ipconfig` dan gunakan IP IPv4 pada jaringan Wi-Fi yang sama; izinkan koneksi port 8000 hanya pada jaringan pengembangan tepercaya.
4. Pertahankan URL API yang sama seperti instalasi lama jika ingin melihat data lokal akun sebelumnya; aplikasi mengisolasi penyimpanan menurut server dan akun.
5. Pada backend, `APP_URL` adalah URL yang bisa dibuka browser penerima email, **tanpa /api**. Jika verifikasi dibuka dari HP fisik, gunakan alamat LAN komputer (jika satu Wi-Fi). Untuk demo dari jaringan berbeda, deploy Laravel dengan HTTPS dan domain publik yang dapat diakses. Jangan memakai localhost sebagai link dari HP.
6. Setelah edit `.env`: `php artisan config:clear`, lalu restart server.

## B. Registrasi email biasa (Gmail dan email valid lain)

Flow:
`Daftar → akun tersimpan → email verifikasi → buka tautan → login email/password → token Sanctum`.

Default `MAIL_MAILER=log` hanya untuk developer: tautan muncul di `storage/logs/laravel.log`, tidak masuk inbox. UI memberitahukan konfigurasi belum mengirim email. Untuk menguji pengiriman sungguhan, konfigurasikan penyedia SMTP.

Contoh Gmail SMTP (isi di file .env lokal, bukan di .env.example):

```dotenv
APP_NAME=MoneyBook
APP_URL=http://IP_KOMPUTER:8000
MAIL_MAILER=smtp
MAIL_SCHEME=smtp
MAIL_HOST=smtp.gmail.com
MAIL_PORT=587
MAIL_USERNAME=ALAMAT_GMAIL_PENGIRIM
MAIL_PASSWORD=APP_PASSWORD_GOOGLE
MAIL_FROM_ADDRESS=ALAMAT_GMAIL_PENGIRIM
MAIL_FROM_NAME=MoneyBook
```

Untuk Gmail pengirim, aktifkan verifikasi dua langkah jika sesuai kebijakan akun dan gunakan App Password jika tersedia. Bukan password login Google. Lihat https://support.google.com/accounts/answer/185833 dan pengaturan SMTP penyedia. Jangan kirim App Password ke chat/GitHub; isi hanya di komputer sendiri. Untuk produksi, gunakan penyedia email transaksional yang sesuai.

Cek folder spam, cek `storage/logs/laravel.log` secara lokal jika email gagal, dan jangan bagikan log yang memuat tautan reset/verify. Jika akun sudah tercatat tetapi pengiriman gagal, masuk halaman login, isi email/password, lalu tekan Kirim ulang verifikasi email.

## C. Login dan daftar langsung Google

Google Sign-In pada Android menggunakan package `google_sign_in` 7.2 dan server Laravel memverifikasi ID token dengan Google API Client (signature, audience, issuer, expiry). Akun Gmail baru dibuat otomatis hanya ketika Google mengonfirmasi email terverifikasi. Google menangani proses autentikasi/interaksi akun pada perangkat; MoneyBook tidak meminta kode OTP atau password Google. Akun manual yang telah terverifikasi dengan email Gmail sama dapat dikaitkan. Akun email belum terverifikasi tidak otomatis ditautkan.

### 1. Siapkan OAuth

- Buka Google Cloud Console pada akun sendiri dan proyek milik MoneyBook. Konfigurasikan branding/consent screen (External/testing jika masih pengujian; tambahkan akun penguji jika dibutuhkan).
- Buat OAuth Client **Android** dengan package name: `id.ac.moneybook.moneybook_personal`.
- Dapatkan SHA-1 dari Android Studio > terminal:
  ```powershell
  cd android
  .\gradlew.bat signingReport
  ```
  Gunakan SHA-1 konfigurasi debug yang benar, dan SHA-1 signing release yang benar ketika merilis. Jangan membagikan keystore.
- Buat OAuth Client **Web application** untuk backend. Salin **Client ID** Web (bukan client secret). Web client ID yang sama dipakai Android dan server.

### 2. Backend

Jalankan `composer update google/apiclient --with-all-dependencies` dari backend. Simpan `composer.lock` hasilnya saat commit. Isi `.env`:

```dotenv
GOOGLE_CLIENT_ID=CLIENT_ID_WEB.apps.googleusercontent.com
```

Jalankan `php artisan migrate` (menambah kolom google_sub tanpa menghapus database), kemudian `php artisan config:clear` dan restart server.

### 3. Flutter

```powershell
flutter pub get
flutter run --dart-define=MONEYBOOK_API_URL=http://10.0.2.2:8000/api --dart-define=MONEYBOOK_GOOGLE_CLIENT_ID=CLIENT_ID_WEB.apps.googleusercontent.com
```

Untuk HP fisik ganti alamat API sesuai LAN; untuk distribusi gunakan HTTPS. Masukkan kedua argumen di Run Configuration Android Studio agar tidak perlu mengetik ulang. Tidak perlu menaruh client secret ke Flutter. Google Play Services harus tersedia di emulator/HP.

Jika tombol Google tidak berfungsi, cek Client ID Web, SHA-1, nama package, daftar test user, dan log server tanpa token. Jangan membuat password Google palsu atau bypass verifikasi.

Dokumentasi resmi:
- https://pub.dev/packages/google_sign_in
- https://pub.dev/packages/google_sign_in_android
- https://developers.google.com/identity/gsi/web/guides/verify-google-id-token
