<?php

use App\Http\Controllers\BusinessProfileController;
use Illuminate\Support\Facades\Route;

Route::view('/', 'welcome')->name('home');

Route::middleware(['auth', 'verified'])->group(function () {
    Route::view('/dashboard', 'dashboard')->name('dashboard');

    Route::get('/owner/business-profile/create', [BusinessProfileController::class, 'create'])
        ->name('business-profile.create');
    Route::post('/owner/business-profile', [BusinessProfileController::class, 'store'])
        ->name('business-profile.store');
    Route::get('/owner/business-profile/{businessProfile}/edit', [BusinessProfileController::class, 'edit'])
        ->whereNumber('businessProfile')
        ->name('business-profile.edit');
    Route::patch('/owner/business-profile/{businessProfile}', [BusinessProfileController::class, 'update'])
        ->whereNumber('businessProfile')
        ->name('business-profile.update');
});

require __DIR__.'/auth.php';
