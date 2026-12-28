<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Auth\Notifications\ResetPassword;
use Illuminate\Auth\Notifications\VerifyEmail;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class MoneyBookEmailFlowTest extends TestCase
{
    use RefreshDatabase;

    public function test_registration_requires_a_signed_email_link_before_login(): void
    {
        Notification::fake();
        $credentials = [
            'email' => 'moneybook@example.com',
            'password' => 'test-password-123',
            'device_name' => 'test-device',
        ];

        $this->postJson('/api/auth/register', $credentials + [
            'name' => 'MoneyBook Test',
            'password_confirmation' => $credentials['password'],
        ])->assertAccepted()->assertJsonMissingPath('token');

        $user = User::query()->where('email', $credentials['email'])->firstOrFail();
        $this->postJson('/api/auth/login', $credentials)->assertForbidden();
        $this->postJson('/api/auth/resend-verification', $credentials)->assertAccepted();

        $notification = Notification::sent($user, VerifyEmail::class)->last();
        $url = $notification->toMail($user)->actionUrl;
        $this->get($url.'&unexpected=value')->assertForbidden();
        $this->get($url)->assertOk();
        $this->assertNotNull($user->fresh()->email_verified_at);
        $this->postJson('/api/auth/login', $credentials)->assertOk()->assertJsonStructure(['token']);
    }

    public function test_reset_password_requires_the_emailed_token(): void
    {
        Notification::fake();
        $user = User::create([
            'name' => 'MoneyBook Test',
            'email' => 'moneybook@example.com',
            'password' => 'old-password-123',
        ]);
        $user->markEmailAsVerified();
        $oldToken = $user->createToken('test-device')->plainTextToken;

        $this->postJson('/api/auth/forgot-password', ['email' => $user->email])
            ->assertAccepted();

        $notification = Notification::sent($user, ResetPassword::class)->first();
        $url = $notification->toMail($user)->actionUrl;
        $this->get($url)->assertOk();
        $fields = [
            'email' => $user->email,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ];
        $this->from($url)->post('/reset-password', $fields + ['token' => 'invalid'])
            ->assertSessionHasErrors('email');
        $this->assertTrue(Hash::check('old-password-123', $user->fresh()->password));

        $this->post('/reset-password', $fields + ['token' => $notification->token])
            ->assertRedirectToRoute('password.complete');
        $this->assertTrue(Hash::check('new-password-123', $user->fresh()->password));
        $this->withToken($oldToken)->getJson('/api/auth/me')->assertUnauthorized();
        $this->from($url)->post('/reset-password', $fields + ['token' => $notification->token])
            ->assertSessionHasErrors('email');
    }
    public function test_gmail_case_is_normalized_without_duplicate_accounts(): void
    {
        Notification::fake();
        $fields = [
            'name' => 'Test',
            'email' => '  TestMoneyBook@GMAIL.COM  ',
            'password' => 'test-password-123',
            'password_confirmation' => 'test-password-123',
            'device_name' => 'test-device',
        ];
        $this->postJson('/api/auth/register', $fields)->assertAccepted();
        $user = User::where('email', 'testmoneybook@gmail.com')->firstOrFail();
        $user->markEmailAsVerified();
        $this->postJson('/api/auth/login', $fields)->assertOk()
            ->assertJsonPath('user.id', $user->id);
        $this->postJson('/api/auth/register', array_replace($fields, [
            'email' => 'testmoneybook@gmail.com',
        ]))->assertUnprocessable();
    }
}
