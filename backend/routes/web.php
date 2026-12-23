<?php

use Illuminate\Support\Facades\Route;

Route::get('/', fn () => response()->json([
    'name' => 'Meeting Management API',
    'health' => '/api/v1/health',
]));
