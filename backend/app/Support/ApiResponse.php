<?php

namespace App\Support;

use Illuminate\Http\JsonResponse;

class ApiResponse
{
    public static function success(string $message, mixed $data = null, int $status = 200): JsonResponse
    {
        return response()->json(['success' => true, 'message' => $message, 'data' => $data], $status);
    }

    public static function error(string $code, string $message, int $status, array $errors = []): JsonResponse
    {
        return response()->json([
            'success' => false, 'message' => $message, 'error_code' => $code, 'errors' => (object) $errors,
        ], $status);
    }
}
