<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Rules\BcryptPasswordSize;
use Illuminate\Auth\Events\PasswordReset;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Password;
use Illuminate\View\View;

class ResetPasswordController extends Controller
{
    public function show(Request $request, string $token): View
    {
        return view('auth.reset-password', [
            'email' => $request->query('email', ''),
            'token' => $token,
            'language' => $this->language($request->query('lang')),
        ]);
    }

    public function complete(Request $request): View
    {
        return view('auth.reset-password-complete', [
            'language' => $this->language($request->query('lang')),
        ]);
    }

    private function language(mixed $value): string
    {
        return in_array($value, ['id', 'en', 'ms'], true) ? $value : 'id';
    }

    public function update(Request $request): RedirectResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string'],
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string', 'min:8', new BcryptPasswordSize, 'confirmed'],
        ]);

        $status = DB::transaction(function () use ($data) {
            $user = User::query()->where('email', $data['email'])->lockForUpdate()->first();
            if (!$user) {
                return null;
            }

            return Password::reset($data, function (User $user, string $password) {
                $user->forceFill(['password' => $password, 'remember_token' => null])->save();
                $user->tokens()->delete();
                event(new PasswordReset($user));
            });
        });

        $language = $this->language($request->input('language'));

        return $status === Password::PASSWORD_RESET
            ? redirect()->route('password.complete', $language === 'id' ? [] : ['lang' => $language])
            : back()->withErrors(['email' => __('moneybook_account.invalid_link', [], $language)]);
    }
}
