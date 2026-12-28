<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Rules\BcryptPasswordSize;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Password;
use Illuminate\Validation\ValidationException;
use Symfony\Component\Mailer\Exception\TransportExceptionInterface;

class AuthController extends Controller
{
    private function normalizeEmail(Request $request): void
    {
        if (is_string($request->input('email'))) {
            $request->merge(['email' => strtolower(trim($request->input('email')))]);
        }
    }

    private function findEmail(string $email, bool $lock = false): ?User
    {
        $query = User::query()->whereRaw('LOWER(email) = ?', [$email]);
        if ($lock) {
            $query->lockForUpdate();
        }
        $matches = $query->limit(2)->get();
        // Refuse ambiguous legacy addresses rather than choosing another account.
        return $matches->count() === 1 ? $matches->first() : null;
    }

    public function register(Request $request): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:8', new BcryptPasswordSize, 'confirmed'],
            'device_name' => ['required', 'string', 'max:100'],
        ], [
            'email.unique' => 'Email sudah digunakan. Jika belum terverifikasi, kirim ulang tautan dari halaman Masuk.',
        ]);

        if (User::query()->whereRaw('LOWER(email) = ?', [$data['email']])->exists()) {
            throw ValidationException::withMessages([
                'email' => ['Email sudah digunakan. Jika belum terverifikasi, kirim ulang tautan dari halaman Masuk.'],
            ]);
        }

        $user = User::create([
            'name' => $data['name'],
            'email' => $data['email'],
            'password' => $data['password'],
        ]);

        return $this->sendVerification($user);
    }

    public function resendVerification(Request $request): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string', 'max:255'],
        ]);
        $user = $this->findEmail($data['email']);

        if (!$user || !Hash::check($data['password'], $user->password)) {
            throw ValidationException::withMessages([
                'email' => ['Email atau password salah.'],
            ]);
        }
        if ($user->hasVerifiedEmail()) {
            return response()->json(['message' => 'Email sudah terverifikasi. Silakan masuk.'], 200);
        }

        return $this->sendVerification($user);
    }

    private function sendVerification(User $user): JsonResponse
    {
        if (in_array(config('mail.default'), ['log', 'array'], true) && !app()->environment('testing')) {
            // Keep local development logging available; the app must not promise delivery.
            if (config('mail.default') === 'log' && app()->environment('local')) {
                $user->sendEmailVerificationNotification();
            }
            return response()->json([
                'code' => 'verification_delivery_failed',
                'message' => 'Akun sudah tercatat, tetapi pengiriman email belum dikonfigurasi. Hubungi pengelola server.',
            ], 503);
        }
        try {
            $user->sendEmailVerificationNotification();
        } catch (TransportExceptionInterface $exception) {
            report($exception);
            return response()->json([
                'code' => 'verification_delivery_failed',
                'message' => 'Akun sudah tercatat, tetapi email belum terkirim. Gunakan Kirim ulang verifikasi dari halaman masuk.',
            ], 503);
        }

        return response()->json([
            'code' => 'verification_required',
            'message' => 'Buka tautan verifikasi di email, lalu masuk ke MoneyBook.',
        ], 202);
    }

    public function login(Request $request): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'device_name' => ['required', 'string', 'max:100'],
        ]);

        return DB::transaction(function () use ($data) {
            $user = $this->findEmail($data['email'], true);

            if (!$user || !Hash::check($data['password'], $user->password)) {
                throw ValidationException::withMessages([
                    'email' => ['Email atau password salah.'],
                ]);
            }

            if (!$user->hasVerifiedEmail()) {
                return response()->json([
                    'code' => 'verification_required',
                    'message' => 'Verifikasi email terlebih dahulu. Kamu bisa mengirim ulang tautannya.',
                ], 403);
            }

            $token = $user->createToken(
                $data['device_name'],
                ['*'],
                now()->addDays(30)
            )->plainTextToken;

            return response()->json([
                'message' => 'Login berhasil',
                'user' => $user,
                'token' => $token,
            ]);
        });
    }

    public function forgotPassword(Request $request): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'email' => ['required', 'email', 'max:255'],
            'language' => ['sometimes', 'string', 'in:id,en,ms'],
        ]);
        $previous = app()->getLocale();
        try {
            app()->setLocale($data['language'] ?? 'id');
            $user = $this->findEmail($data['email']);
            if ($user) {
                Password::sendResetLink(['email' => $user->email]);
            }
        } catch (TransportExceptionInterface $exception) {
            report($exception);
        } finally {
            app()->setLocale($previous);
        }

        return response()->json([
            'message' => 'Jika email terdaftar, tautan reset akan dikirim.',
        ], 202);
    }

    public function changePassword(Request $request): JsonResponse
    {
        $data = $request->validate([
            'current_password' => ['required', 'string', 'max:255'],
            'password' => ['required', 'string', 'min:8', new BcryptPasswordSize, 'confirmed', 'different:current_password'],
        ], [
            'password.different' => 'Gunakan kata sandi yang berbeda.',
        ]);

        DB::transaction(function () use ($request, $data) {
            $user = User::query()->lockForUpdate()->findOrFail($request->user()->id);
            if (!Hash::check($data['current_password'], $user->password)) {
                throw ValidationException::withMessages([
                    'current_password' => ['Kata sandi saat ini salah.'],
                ]);
            }

            $user->forceFill(['password' => $data['password'], 'remember_token' => null])->save();
            Password::deleteToken($user);
            $user->tokens()->delete();
        });

        return response()->json(null, 204);
    }

    public function me(Request $request): JsonResponse
    {
        return response()->json([
            'user' => $request->user(),
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return response()->json([
            'message' => 'Logout berhasil',
        ]);
    }
}
