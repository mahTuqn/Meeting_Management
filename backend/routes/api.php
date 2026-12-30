<?php

use App\Http\Controllers\Api\V1\SystemController;
use App\Http\Controllers\Api\V1\AuthController;
use App\Http\Controllers\Api\V1\UserController;
use App\Http\Middleware\RequireSessionAuthentication;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function (): void {
    Route::middleware('web')->group(function (): void {
        Route::post('/auth/login', [AuthController::class, 'login'])->middleware('throttle:6,1');
        Route::middleware([RequireSessionAuthentication::class, 'auth:web'])->group(function (): void {
            Route::get('/auth/me', [AuthController::class, 'me']);
            Route::post('/auth/logout', [AuthController::class, 'logout']);
            Route::post('/users', [UserController::class, 'store']);
        });
    });
    Route::get('/health', [SystemController::class, 'health']);

    if (app()->environment('local', 'testing')) {
        Route::get('/schema', [SystemController::class, 'schema']);
    }
});
