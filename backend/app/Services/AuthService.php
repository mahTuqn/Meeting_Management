<?php

namespace App\Services;

use App\Exceptions\AuthOperationException;
use App\Models\User;
use App\Repositories\Contracts\UserRepositoryInterface;
use App\Support\Database\AuditContext;
use Illuminate\Database\QueryException;
use Illuminate\Support\Facades\Auth;

class AuthService
{
    public function __construct(
        private readonly UserRepositoryInterface $users,
        private readonly AuditContext $audit,
    ) {}

    public function login(string $email, string $password): array
    {
        $guard = Auth::guard('web');
        if (! $guard->validate(['email' => $email, 'password' => $password])) {
            throw new AuthOperationException('INVALID_CREDENTIALS', 'Email hoặc mật khẩu không đúng.', 401);
        }

        $user = $guard->getLastAttempted();
        if ($user->status !== 'active') {
            throw new AuthOperationException(
                $user->status === 'locked' ? 'ACCOUNT_LOCKED' : 'ACCOUNT_INACTIVE',
                'Tài khoản không hoạt động.', 403
            );
        }

        $guard->login($user);
        request()->session()->regenerate();

        return $this->users->profile($user);
    }

    public function me(User $user): array
    {
        $this->ensureActive($user);

        return $this->users->profile($user);
    }

    public function logout(): void
    {
        Auth::guard('web')->logout();
        request()->session()->invalidate();
        request()->session()->regenerateToken();
    }

    public function register(User $actor, array $data): array
    {
        $this->ensureActive($actor);
        if (! $this->users->canManageUsers($actor)) {
            throw new AuthOperationException('FORBIDDEN', 'Bạn không có quyền quản lý người dùng.', 403);
        }

        $employeeCode = $data['employee_code'] ?? null;
        if ($this->users->identityExists($data['email'], $employeeCode)) {
            throw new AuthOperationException('USER_ALREADY_EXISTS', 'Email hoặc mã nhân viên đã tồn tại.', 409);
        }
        $referenceErrors = $this->users->registrationReferenceErrors($data['department_id'], $data['role_ids']);
        if ($referenceErrors !== []) {
            throw new AuthOperationException('VALIDATION_ERROR', 'Phòng ban hoặc vai trò không hợp lệ.', 422, $referenceErrors);
        }

        try {
            $user = $this->audit->run((string) $actor->id, 'Tạo tài khoản', function () use ($data, $actor) {
                $attributes = [
                    'id' => 'U'.strtoupper(bin2hex(random_bytes(12))),
                    'employee_code' => $data['employee_code'] ?? null,
                    'full_name' => $data['full_name'],
                    'email' => $data['email'],
                    'password' => $data['password'],
                    'phone' => $data['phone'] ?? null,
                    'department_id' => $data['department_id'],
                ];

                return $this->users->createWithRoles($attributes, $data['role_ids'], (string) $actor->id);
            });
        } catch (QueryException $exception) {
            if (($exception->errorInfo[1] ?? null) === 1062) {
                throw new AuthOperationException('USER_ALREADY_EXISTS', 'Email hoặc mã nhân viên đã tồn tại.', 409);
            }
            throw $exception;
        }

        return $this->users->profile($user);
    }

    private function ensureActive(User $user): void
    {
        if ($user->status !== 'active') {
            throw new AuthOperationException(
                $user->status === 'locked' ? 'ACCOUNT_LOCKED' : 'ACCOUNT_INACTIVE',
                'Tài khoản không hoạt động.', 403
            );
        }
    }
}
