<?php

use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use App\Exceptions\AuthOperationException;
use App\Support\ApiResponse;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Illuminate\Foundation\Configuration\Middleware $middleware): void {
        // Cấu hình middleware dùng chung tại đây.
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $exceptions->dontReport([AuthOperationException::class]);
        $exceptions->render(function (AuthOperationException $exception, Request $request) {
            return ApiResponse::error($exception->errorCode, $exception->getMessage(), $exception->status, $exception->errors);
        });
        $exceptions->render(function (ValidationException $exception, Request $request) {
            if ($request->is('api/*')) {
                return ApiResponse::error('VALIDATION_ERROR', 'Dữ liệu không hợp lệ.', 422, $exception->errors());
            }
        });
        $exceptions->render(function (AuthenticationException $exception, Request $request) {
            if ($request->is('api/*')) {
                return ApiResponse::error('UNAUTHENTICATED', 'Vui lòng đăng nhập.', 401);
            }
        });
        $exceptions->render(function (HttpExceptionInterface $exception, Request $request) {
            if ($request->is('api/*') && $exception->getStatusCode() === 419) {
                return ApiResponse::error('CSRF_TOKEN_MISMATCH', 'Phiên xác thực đã hết hạn.', 419);
            }
        });
        $exceptions->shouldRenderJsonWhen(
            fn (Request $request, Throwable $exception) => $request->is('api/*') || $request->expectsJson()
        );
    })->create();
