<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Auth\Notifications\ResetPassword;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class PasswordManagementTest extends TestCase
{
    use RefreshDatabase;

    public function test_authenticated_user_changes_password_and_revokes_tokens(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('Pixel 8')->plainTextToken;
        $user->createToken('Another device');
        $data = ['password' => 'New-strong-123', 'password_confirmation' => 'New-strong-123'];

        $this->withToken($token)->postJson('/api/auth/change-password', [
            ...$data, 'current_password' => 'incorrect',
        ])->assertUnprocessable()->assertJsonValidationErrors('current_password');

        $this->withToken($token)->postJson('/api/auth/change-password', [
            ...$data, 'current_password' => 'password',
        ])->assertNoContent();

        $this->assertTrue(Hash::check($data['password'], $user->fresh()->password));
        $this->assertSame(0, $user->tokens()->count());
    }

    public function test_reset_form_and_success_page_accept_a_supported_language(): void
    {
        $this->get(route('password.reset', ['token' => 'example', 'lang' => 'ms']))
            ->assertOk()->assertSee('Tetapkan semula kata laluan');
        $this->get(route('password.complete', ['lang' => 'en']))
            ->assertOk()->assertSee('Password updated');
    }

    public function test_reset_requests_have_the_same_response_and_token_is_single_use(): void
    {
        Notification::fake();
        $user = User::factory()->create();
        $user->createToken('Pixel 8');
        $existing = $this->postJson('/api/auth/forgot-password', ['email' => $user->email]);
        $unknown = $this->postJson('/api/auth/forgot-password', ['email' => 'unknown@example.net']);
        $existing->assertAccepted();
        $unknown->assertAccepted()->assertExactJson($existing->json());

        $reset = Notification::sent($user, ResetPassword::class)->sole();
        $data = [
            'email' => $user->email,
            'token' => $reset->token,
            'password' => 'Another-strong-123',
            'password_confirmation' => 'Another-strong-123',
        ];
        $url = route('password.reset', ['token' => $reset->token, 'email' => $user->email]);
        $this->get($url)->assertOk();
        $this->from($url)->post(route('password.update'), $data)->assertRedirectToRoute('password.complete');
        $this->assertTrue(Hash::check($data['password'], $user->fresh()->password));
        $this->assertSame(0, $user->tokens()->count());

        $this->from($url)->post(route('password.update'), $data)->assertRedirect($url)->assertSessionHasErrors('email');
    }
}
