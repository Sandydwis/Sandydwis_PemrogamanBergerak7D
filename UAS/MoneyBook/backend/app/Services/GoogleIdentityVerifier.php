<?php

namespace App\Services;

use Google\Client;

class GoogleIdentityVerifier
{
    public function verify(string $idToken): ?array
    {
        $clientId = config('services.google.client_id');
        if (!is_string($clientId) || trim($clientId) === '' || !class_exists(Client::class)) {
            abort(503, 'Google Sign-In belum dikonfigurasi pada server.');
        }

        // The official library checks signature, audience, issuer and expiration.
        try {
            $client = new Client(['client_id' => $clientId]);
            $claims = $client->verifyIdToken($idToken);
        } catch (\Exception) {
            return null;
        }

        return is_array($claims) ? $claims : null;
    }
}
