# Integrasi ke GitHub yang sudah ada

Repositori: https://github.com/Sandydwis/Sandydwis_PemrogamanBergerak7D

**Jangan push sebelum build, konfigurasi dan tes selesai.** Repo publik sebelumnya memiliki file `UAS/Source Code/project/MoneyBooklaravel/.env` yang sudah pernah tercatat. Jangan commit ulang file tersebut. Jika isinya berisi kredensial aktif, rotasi pada layanan terkait terlebih dahulu; sekadar menghapus file dalam commit baru tidak menghapus histori Git. Hindari force push tanpa rencana backup.

1. Backup folder aplikasi aktif dan database Laravel terlebih dahulu. Simpan backup di luar repository.
2. Pada clone repo yang sudah terhubung GitHub, buat branch revisi: `git switch -c revisi-moneybook-uas`.
3. Ganti hanya folder project UAS menggunakan folder MoneyBook hasil revisi (`UAS/Source Code/MoneyBook`). Cocokkan file lokal terbaru yang belum dipush terlebih dahulu; jangan menimpa perubahan kamu.
4. Setelah memastikan versi yang aktif build dan semua perubahan terbaru sudah digabung, pindahkan folder duplikat/backup/versi logo lama ke luar repo. Pertahankan folder Tugas1, UTS dan dokumen penilaian. File `.env` hanya boleh disimpan lokal di backend dan diabaikan Git.
5. Salin `docs/README_GITHUB_TEMPLATE.md` menjadi `README.md` di root repo agar tampil di halaman awal GitHub. Salin screenshot hasil uji yang tidak memuat data pribadi dan tambahkan tautan gambar yang benar.
6. Buka project MoneyBook dari Android Studio, lakukan flutter pub get, setup backend, migrasi, uji dan build. Untuk APK demo lokal, gunakan backend HTTPS dan ID OAuth web yang sama:
   ```powershell
   flutter build apk --release --dart-define=MONEYBOOK_API_URL=https://DOMAIN_API/api --dart-define=MONEYBOOK_GOOGLE_CLIENT_ID=CLIENT_ID_WEB.apps.googleusercontent.com
   ```
   Konfigurasi signing release pada source asli memakai debug key; untuk rilis publik perlu keystore rilis milik pengembang yang tidak masuk GitHub.
7. Pastikan `pubspec.lock` dan `backend/composer.lock` sudah diperbarui setelah instalasi. Lihat perubahan dengan git status dan git diff. Periksa daftar file yang pernah terlacak:
   ```powershell
   git ls-files | Select-String -Pattern '(\.env$|\.jks$|\.keystore$|local.properties$|database.sqlite$)'
   ```
8. Add file yang sudah diperiksa, commit dan push branch:
   ```powershell
   git add -- "UAS/Source Code/MoneyBook" README.md
   git diff --cached --stat
   git commit -m "Consolidate MoneyBook and improve authentication and receipt OCR"
   git push -u origin revisi-moneybook-uas
   ```
   Penghapusan folder duplikat lama perlu di-stage setelah kamu memastikan backup dan perubahan sesuai; periksa kembali sebelum commit. Setelah semua tes lulus, merge branch melalui GitHub atau Android Studio sesuai alur tugasmu.
