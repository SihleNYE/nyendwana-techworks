<?php

namespace Tests\Feature;

use App\Models\BusinessProfile;
use App\Models\User;
use Illuminate\Auth\Notifications\VerifyEmail;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class BusinessProfileSecurityTest extends TestCase
{
    use RefreshDatabase;

    public function test_registration_sends_an_email_verification_notification(): void
    {
        Notification::fake();

        $this->post(route('register'), [
            'name' => 'New Owner',
            'email' => 'new-owner@example.test',
            'password' => 'Safe-test-password-2026',
            'password_confirmation' => 'Safe-test-password-2026',
        ]);

        $user = User::query()->where('email', 'new-owner@example.test')->firstOrFail();
        Notification::assertSentTo($user, VerifyEmail::class);
    }

    public function test_password_reset_request_does_not_reveal_account_existence(): void
    {
        $genericMessage = 'If an account exists for that address, a password reset link has been sent.';
        Notification::fake();

        $this->from(route('password.request'))
            ->post(route('password.email'), ['email' => 'missing@example.test'])
            ->assertRedirect(route('password.request'))
            ->assertSessionHas('status', $genericMessage)
            ->assertSessionHasNoErrors();

        $user = User::factory()->create();
        $this->from(route('password.request'))
            ->post(route('password.email'), ['email' => $user->email])
            ->assertRedirect(route('password.request'))
            ->assertSessionHas('status', $genericMessage)
            ->assertSessionHasNoErrors();

        Notification::assertSentTo($user, \Illuminate\Auth\Notifications\ResetPassword::class);
    }

    public function test_owner_routes_require_sign_in_and_email_verification(): void
    {
        $this->get(route('business-profile.create'))->assertRedirect(route('login'));

        $unverified = User::factory()->unverified()->create();
        $this->actingAs($unverified)
            ->get(route('dashboard'))
            ->assertRedirect(route('verification.notice'));
    }

    public function test_verified_owner_can_create_and_edit_their_private_profile(): void
    {
        $owner = User::factory()->create(['email_verified_at' => now()]);
        $payload = [
            'business_name' => 'Harbour Hands',
            'about' => 'Handmade pieces from Gqeberha.',
            'whatsapp_number' => '+27 82 123 4567',
        ];

        $this->actingAs($owner)
            ->post(route('business-profile.store'), $payload)
            ->assertRedirect(route('dashboard'));

        $profile = BusinessProfile::query()->where('user_id', $owner->id)->firstOrFail();
        $this->assertSame('Harbour Hands', $profile->business_name);
        $this->assertDatabaseCount('business_profiles', 1);

        $this->get(route('business-profile.edit', $profile))->assertOk();
        $this->get('/business-profiles/'.$profile->id)->assertNotFound();
        $this->get(route('home'))->assertDontSee('Harbour Hands');

        $this->patch(route('business-profile.update', $profile), [
            ...$payload,
            'business_name' => 'Harbour Hands Studio',
        ])->assertRedirect(route('dashboard'));

        $this->assertDatabaseHas('business_profiles', [
            'id' => $profile->id,
            'user_id' => $owner->id,
            'business_name' => 'Harbour Hands Studio',
        ]);
    }

    public function test_another_verified_owner_cannot_view_or_change_a_profile(): void
    {
        $owner = User::factory()->create(['email_verified_at' => now()]);
        $other = User::factory()->create(['email_verified_at' => now()]);
        $profile = $owner->businessProfile()->create([
            'business_name' => 'Private Business',
            'about' => 'Owner only.',
            'whatsapp_number' => '+27 82 111 2222',
        ]);

        $this->actingAs($other)
            ->get(route('business-profile.edit', $profile))
            ->assertForbidden();

        $this->patch(route('business-profile.update', $profile), [
            'business_name' => 'Taken over',
            'about' => 'Nope',
            'whatsapp_number' => '+27 82 333 4444',
        ])->assertForbidden();

        $this->assertDatabaseHas('business_profiles', [
            'id' => $profile->id,
            'user_id' => $owner->id,
            'business_name' => 'Private Business',
        ]);
    }

    public function test_profile_fields_are_validated_server_side(): void
    {
        $owner = User::factory()->create(['email_verified_at' => now()]);

        $this->actingAs($owner)
            ->post(route('business-profile.store'), [
                'business_name' => str_repeat('x', 101),
                'about' => str_repeat('a', 1001),
                'whatsapp_number' => 'not a phone number',
                'user_id' => 999,
            ])
            ->assertSessionHasErrors(['business_name', 'about', 'whatsapp_number']);

        $this->assertDatabaseCount('business_profiles', 0);
    }
}
