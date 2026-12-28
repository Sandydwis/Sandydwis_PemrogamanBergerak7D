<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\GoogleIdentityVerifier;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class GoogleAuthTest extends TestCase
{
    use RefreshDatabase;

    private function claims(?array $claims): void
    {
        $this->mock(GoogleIdentityVerifier::class, function ($mock) use ($claims) {
            $mock->shouldReceive('verify')->with('test-token')->andReturn($claims);
        });
    }

    private function requestGoogle()
    {
        return $this->postJson('/api/auth/google', [
            'id_token' => 'test-token',
            'device_name' => 'test-phone',
        ]);
    }

    public function test_first_google_login_registers_then_reuses_the_account(): void
    {
        $this->claims(['sub' => '123456', 'email' => 'moneybook@gmail.com', 'email_verified' => true, 'name' => 'MoneyBook']);
        $first = $this->requestGoogle()->assertOk()->assertJsonStructure(['token', 'user' => ['id', 'email']]);
        $this->requestGoogle()->assertOk()->assertJsonPath('user.id', $first->json('user.id'));
        $this->assertDatabaseCount('users', 1);
        $this->assertTrue(User::firstOrFail()->hasVerifiedEmail());
        $this->withToken($first->json('token'))->getJson('/api/auth/me')->assertOk();
    }

    public function test_invalid_and_unverified_tokens_are_rejected(): void
    {
        $this->claims(null);
        $this->requestGoogle()->assertUnauthorized();
        $this->claims(['sub' => '123456', 'email' => 'moneybook@gmail.com', 'email_verified' => false]);
        $this->requestGoogle()->assertUnauthorized();
        $this->assertDatabaseCount('users', 0);
    }

    public function test_verified_email_account_is_reused(): void
    {
        $user = User::create(['name' => 'Test', 'email' => 'moneybook@gmail.com', 'password' => 'manual-password']);
        $user->markEmailAsVerified();
        $this->claims(['sub' => '123456', 'email' => $user->email, 'email_verified' => true]);
        $this->requestGoogle()->assertOk()->assertJsonPath('user.id', $user->id);
        $this->assertTrue(Hash::check('manual-password', $user->fresh()->password));
        $this->assertDatabaseCount('users', 1);
    }

    public function test_unverified_existing_email_is_not_automatically_linked(): void
    {
        $user = User::create(['name' => 'Test', 'email' => 'moneybook@gmail.com', 'password' => 'manual-password']);
        $this->claims(['sub' => '123456', 'email' => $user->email, 'email_verified' => true]);
        $this->requestGoogle()->assertConflict();
        $this->assertNull($user->fresh()->google_sub);
    }
}
