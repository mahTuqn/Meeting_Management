<?php

use App\Http\Controllers\Api\V1\SystemController;
use Illuminate\Support\Facades\Route;

Route::prefix('v1')->group(function (): void {
    Route::get('/health', [SystemController::class, 'health']);

    if (app()->environment('local', 'testing')) {
        Route::get('/schema', [SystemController::class, 'schema']);
    }
});
