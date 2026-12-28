# Catatan perubahan — 21 Desember 2026

- Basis: folder UAS/Source Code/MoneyBook versi 2.3.0+4 dan MoneyBook-Backend (commit 3925957). Salinan project/MoneybookFlutter versi 2.1.0+2, backup, dan paket logo tidak dijadikan source aktif.
- Frontend root Flutter dipertahankan, Laravel dipindah sebagai backend/ agar mudah dibuka Android Studio.
- Parser nota: pulihkan control character backspace yang salah dan regex digit/spasi, perbaiki deteksi tanggal, hash, alamat, nilai total dan pemisahan item. Foto normal/kontras dibandingkan, hasil berbeda diperingatkan.
- Auth email: normalisasi email, hindari duplikasi kapital, pesan ketika pengiriman verifikasi belum aktif/gagal, alur reset tetap generik.
- Google Sign-In: tombol login/daftar Android, verifikasi server resmi, migrasi google_sub dan tes skenario. Perlu OAuth Web/Android Client ID, SHA-1, dependensi dan uji perangkat.
- .env duplikat tidak dibawa; file .bak dan direktori duplikat tidak disertakan. Tidak mengubah repo asli.
- Lockfile asli dipertahankan sebagai titik awal dan **belum sesuai** dengan dua dependensi baru. Jalankan Flutter pub get dan Composer update sesuai README, lalu commit lockfile hasil aktual.
- Screenshot, APK, hasil pengujian aktual, dan upload GitHub final masih perlu diselesaikan setelah build dan konfigurasi.

Pemeriksaan statis: 10 uji pola regex (JavaScript dengan regex dari source Dart) berhasil, serta file JSON dapat diparse. Ini bukan pengganti flutter test atau Laravel test.
