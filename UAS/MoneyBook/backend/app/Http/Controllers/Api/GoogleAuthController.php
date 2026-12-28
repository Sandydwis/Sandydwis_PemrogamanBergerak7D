<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\GoogleIdentityVerifier;
use Illuminate\Http\JsonResponse;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class GoogleAuthController extends Controller
{
    public function __invoke(Request $request, GoogleIdentityVerifier $verifier): JsonResponse
    {
        $data = $request->validate([
            'id_token' => ['required', 'string', 'max:10000'],
            'device_name' => ['required', 'string', 'max:100'],
        ]);
        $claims = $verifier->verify($data['id_token']);
        $subject = $claims['sub'] ?? null;
        $email = strtolower(trim(is_string($claims['email'] ?? null) ? $claims['email'] : ''));
        // Scope this student app to Gmail identities, for which Google is authoritative.
        if (!is_string($subject) || $subject === '' || strlen($subject) > 255 ||
            !in_array($claims['email_verified'] ?? false, [true, 'true'], true) ||
            !filter_var($email, FILTER_VALIDATE_EMAIL) || !str_ends_with($email, '@gmail.com')) {
            return response()->json(['message' => 'Akun Google tidak valid. Gunakan Gmail terverifikasi.'], 401);
        }

        try {
            return DB::transaction(function () use ($data, $claims, $subject, $email) {
                $user = User::query()->where('google_sub', $subject)->lockForUpdate()->first();
                if (!$user) {
                    $matches = User::query()->whereRaw('LOWER(email) = ?', [$email])
                        ->lockForUpdate()->limit(2)->get();
                    if ($matches->count() > 1) {
                        return response()->json(['message' => 'Email memiliki konflik akun. Hubungi pengelola.'], 409);
                    }
                    $user = $matches->first();
                    if ($user && (!$user->hasVerifiedEmail() || $user->google_sub !== null)) {
                        return response()->json([
                            'message' => 'Akun email sudah ada. Verifikasi akun tersebut atau gunakan pemulihan kata sandi sebelum masuk dengan Google.',
                        ], 409);
                    }
                    if (!$user) {
                        $name = is_string($claims['name'] ?? null) ? trim($claims['name']) : '';
                        $user = new User([
                            'name' => Str::limit($name !== '' ? $name : Str::before($email, '@'), 100, ''),
                            'email' => $email,
                            // Google-only accounts can set an email password through verified reset.
                            'password' => Str::random(64),
                        ]);
                    }
                    $user->forceFill(['google_sub' => $subject, 'email_verified_at' => $user->email_verified_at ?? now()])->save();
                }
                $token = $user->createToken($data['device_name'], ['*'], now()->addDays(30))->plainTextToken;
                return response()->json(['message' => 'Login Google berhasil', 'user' => $user, 'token' => $token]);
            }, 3);
        } catch (UniqueConstraintViolationException) {
            return response()->json(['message' => 'Akun sedang dibuat. Silakan coba masuk kembali.'], 409);
        }
    }
}
