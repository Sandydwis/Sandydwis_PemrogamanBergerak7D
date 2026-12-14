<?php

use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

Route::get('/reset-password/{token}', [\App\Http\Controllers\Auth\ResetPasswordController::class, 'show'])
    ->middleware('throttle:15,1,password-reset-form')->name('password.reset');
Route::post('/reset-password', [\App\Http\Controllers\Auth\ResetPasswordController::class, 'update'])
    ->middleware('throttle:6,1,password-reset-submit')->name('password.update');
Route::get('/password-updated', [\App\Http\Controllers\Auth\ResetPasswordController::class, 'complete'])
    ->name('password.complete');
