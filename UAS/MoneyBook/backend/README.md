# MoneyBook API

Backend Laravel/Sanctum untuk autentikasi akun dan push sinkronisasi transaksi. Baca [README proyek](../README.md) dan [konfigurasi autentikasi](../docs/AUTENTIKASI.md).

Endpoint utama: POST /api/auth/register, /api/auth/login, /api/auth/google, /api/auth/resend-verification, /api/auth/forgot-password, /api/auth/logout, /api/auth/change-password; GET /api/auth/me; POST /api/sync/push. Pemeriksaan kesehatan GET /up.
