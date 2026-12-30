<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\RegisterUserRequest;
use App\Services\AuthService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;

class UserController extends Controller
{
    public function __construct(private readonly AuthService $service) {}

    public function store(RegisterUserRequest $request): JsonResponse
    {
        return ApiResponse::success(
            'Tạo tài khoản thành công', $this->service->register($request->user('web'), $request->validated()), 201
        );
    }
}
