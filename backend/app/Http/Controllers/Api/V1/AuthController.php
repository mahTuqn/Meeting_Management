<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Auth\LoginRequest;
use App\Services\AuthService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AuthController extends Controller
{
    public function __construct(private readonly AuthService $service) {}

    public function login(LoginRequest $request): JsonResponse
    {
        $data = $request->validated();

        return ApiResponse::success('Đăng nhập thành công', $this->service->login($data['email'], $data['password']));
    }

    public function me(Request $request): JsonResponse
    {
        return ApiResponse::success('Lấy thông tin tài khoản thành công', $this->service->me($request->user('web')));
    }

    public function logout(): JsonResponse
    {
        $this->service->logout();

        return ApiResponse::success('Đăng xuất thành công');
    }
}
