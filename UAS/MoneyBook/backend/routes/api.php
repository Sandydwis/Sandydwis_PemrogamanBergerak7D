<?php
use App\Http\Controllers\Api\SyncController;
use App\Http\Controllers\Api\AuthController;
use Illuminate\Support\Facades\Route;

Route::prefix('auth')
    ->middleware('throttle:10,1')
    ->group(function () {
        Route::post('/register', [AuthController::class, 'register']);
        Route::post('/resend-verification', [AuthController::class, 'resendVerification'])->middleware('throttle:3,1,verification-resend');
        Route::post('/google', [\App\Http\Controllers\Api\GoogleAuthController::class, '__invoke']);
        Route::post('/login', [AuthController::class, 'login']);
        Route::post('/forgot-password', [AuthController::class, 'forgotPassword'])->middleware('throttle:5,1,password-reset-request');
    });

Route::middleware('auth:sanctum')->group(function () {
    Route::post('/auth/logout', [AuthController::class, 'logout']);
});

Route::middleware(['auth:sanctum', 'verified'])->group(function () {
    Route::get('/auth/me', [AuthController::class, 'me']);
    Route::post('/auth/change-password', [AuthController::class, 'changePassword'])->middleware('throttle:5,1,password-change');
    Route::post('/sync/push', [SyncController::class, 'push']);
});


