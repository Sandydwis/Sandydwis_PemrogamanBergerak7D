# MoneyBook Personal — Pemrograman Bergerak

<p align="center"><img src="UAS/Source%20Code/MoneyBook/assets/branding/moneybook_logo.png" width="140" alt="MoneyBook"></p>

**Sandy Dwi Setianto | 2305101093 | 7D**  
Teknik Informatika · Universitas PGRI Madiun · 2026

MoneyBook Personal adalah aplikasi pencatatan keuangan pribadi berbasis Android dengan pencatatan pemasukan/pengeluaran, pengelolaan dompet, rekap, target tabungan dan pemindaian nota menggunakan OCR.

## Proyek dan dokumen

- [Source code UAS — MoneyBook](UAS/Source%20Code/MoneyBook)
- [Panduan setup dan fitur](UAS/Source%20Code/MoneyBook/README.md)
- [Konfigurasi email dan Google](UAS/Source%20Code/MoneyBook/docs/AUTENTIKASI.md)
- [Pengujian](UAS/Source%20Code/MoneyBook/docs/PENGUJIAN.md)
- [Dokumentasi screenshot aplikasi](UAS/Source%20Code/MoneyBook/docs/screenshots)
- [Tugas 1 — Analisis kebutuhan](Tugas1%20Spesifikasi%20Kebutuhan)
- [Dokumen UTS](UTS)

## Arsitektur

Flutter/Dart (Android) → layanan data SQLite dan Google ML Kit OCR → REST API Laravel/Sanctum untuk autentikasi dan push transaksi akun. Source mobile dan backend berada dalam satu folder MoneyBook.

Untuk menjalankan aplikasi dari Android Studio, buka folder MoneyBook dan ikuti README proyek. Pengujian nyata, screenshot, dan APK final dilengkapi setelah setup selesai.
