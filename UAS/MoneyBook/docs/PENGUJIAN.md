# Pengujian UAS MoneyBook

## Status

Salinan source GitHub 2.3.0+4 dikonsolidasikan dengan backend Laravel. Ini merupakan kandidat revisi, belum terverifikasi melalui Flutter/Android runtime, SMTP live, Google OAuth live atau PHP/Laravel runtime. Lockfile perlu diselesaikan ulang sesuai panduan. Jangan menulis status lulus sebelum diuji.

## Checklist

| Skenario | Hasil yang diharapkan | Aktual |
|---|---|---|
| Backend /up | HTTP 200 | Belum diuji |
| Daftar email baru | Akun tercatat, email verifikasi diterima | Belum diuji |
| Login sebelum verifikasi | Ditolak + instruksi verifikasi | Belum diuji |
| Buka link dari HP | Verifikasi berhasil | Belum diuji |
| Login email terverifikasi | Beranda, akun yang benar | Belum diuji |
| Login dengan kapital berbeda | Akun sama | Belum diuji |
| Daftar Google baru | Pilih Gmail, akun dibuat, masuk | Belum diuji |
| Login Google kedua kali | Akun yang sama, bukan akun ganda | Belum diuji |
| Batal pilih Google | Tetap di halaman login | Belum diuji |
| Lupa password dan logout | Link valid, token berakhir | Belum diuji |
| Scan kamera (nota minimarket) | Total, tanggal, toko cocok | Belum diuji |
| Scan galeri (nota restoran) | Item dan nominal dapat dikoreksi | Belum diuji |
| Nota pudar / miring | Tidak menebak; peringatan dan input manual | Belum diuji |
| Total berbeda dengan tunai | Total transaksi, bukan uang tunai | Belum diuji |
| Offline lalu online | Catatan lokal tetap ada; push perubahan | Belum diuji |
| Akun A/B | Data lokal dan server terpisah | Belum diuji |
| Tutup/buka app | Catatan tetap ada | Belum diuji |

## Uji akurasi OCR

Ambil minimal 10–15 nota yang berbeda (minimarket, restoran, nota tulisan cetak, jumlah kolom berbeda, tanggal numerik/bulan nama, cahaya baik/buruk) dan catat ground truth manual. Hitung akurasi per kolom = jumlah hasil benar dibanding jumlah nota yang mengandung kolom tersebut. Jangan menghitung hasil koreksi pengguna sebagai hasil OCR otomatis. Foto harus fokus, semua tepi terlihat, rata, cahaya cukup.

## Jadwal hingga Jumat, 25 Desember 2026

- Senin: konfigurasi backend dan uji login email; periksa build.
- Selasa: konfigurasi Google OAuth dan tes akun baru/lama, lupa password.
- Rabu: uji nota riil, revisi parser jika hasil salah.
- Kamis: tes regresi, tangkap screenshot, rapikan README dan APK.
- Jumat: verifikasi proyek fresh clone, push dan cek GitHub.

