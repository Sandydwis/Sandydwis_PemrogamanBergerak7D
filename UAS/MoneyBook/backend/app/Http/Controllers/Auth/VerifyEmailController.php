<?php

namespace App\Http\Controllers\Auth;

use App\Http\Controllers\Controller;
use App\Models\User;
use Illuminate\Auth\Events\Verified;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;

class VerifyEmailController extends Controller
{
    public function __invoke(int $id, string $hash): View
    {
        DB::transaction(function () use ($id, $hash): void {
            $user = User::query()->lockForUpdate()->findOrFail($id);
            abort_unless(hash_equals(sha1($user->getEmailForVerification()), $hash), 403);
            if (!$user->hasVerifiedEmail() && $user->markEmailAsVerified()) {
                DB::afterCommit(fn () => event(new Verified($user)));
            }
        });

        return view('auth.password-reset-complete', ['verified' => true]);
    }
}
