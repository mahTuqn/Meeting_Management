<?php

namespace App\Http\Middleware;

use App\Support\ApiResponse;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RequireSessionAuthentication
{
    public function handle(Request $request, Closure $next): Response
    {
        if ($request->bearerToken() !== null) {
            return ApiResponse::error('UNAUTHENTICATED', 'Vui lòng đăng nhập.', 401);
        }

        return $next($request);
    }
}
