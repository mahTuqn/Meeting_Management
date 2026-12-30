<?php

namespace App\Repositories\Eloquent;

use App\Models\User;
use App\Repositories\Contracts\UserRepositoryInterface;
use Illuminate\Support\Facades\DB;

class UserRepository implements UserRepositoryInterface
{
    public function profile(User $user): array
    {
        $department = DB::table('departments')->where('id', $user->department_id)->first(['id', 'name']);
        $roles = DB::table('roles as r')
            ->join('user_role as ur', 'ur.role_id', '=', 'r.id')
            ->where('ur.user_id', $user->id)->where('r.status', 'active')
            ->get(['r.id', 'r.role_code', 'r.name', 'r.can_create_meeting', 'r.can_manage_other_meetings', 'r.can_manage_users']);

        return [
            'id' => (string) $user->id,
            'full_name' => $user->full_name,
            'email' => $user->email,
            'employee_code' => $user->employee_code,
            'avatar_url' => $user->avatar_url,
            'status' => $user->status,
            'department' => $department ? ['id' => (string) $department->id, 'name' => $department->name] : null,
            'roles' => $roles->map(fn ($role) => [
                'id' => (string) $role->id, 'role_code' => $role->role_code, 'name' => $role->name,
            ])->all(),
            'permissions' => [
                'can_create_meeting' => $roles->contains(fn ($r) => (bool) $r->can_create_meeting),
                'can_manage_other_meetings' => $roles->contains(fn ($r) => (bool) $r->can_manage_other_meetings),
                'can_manage_users' => $roles->contains(fn ($r) => (bool) $r->can_manage_users),
            ],
        ];
    }

    public function canManageUsers(User $user): bool
    {
        return $user->status === 'active' && DB::table('user_role as ur')
            ->join('roles as r', 'r.id', '=', 'ur.role_id')
            ->where('ur.user_id', $user->id)->where('r.status', 'active')
            ->where('r.can_manage_users', 1)->exists();
    }

    public function registrationReferenceErrors(string $departmentId, array $roleIds): array
    {
        $errors = [];
        if (! DB::table('departments')->where('id', $departmentId)->where('status', 'active')->exists()) {
            $errors['department_id'] = ['Phòng ban không tồn tại hoặc không hoạt động.'];
        }
        if (DB::table('roles')->whereIn('id', $roleIds)->where('status', 'active')->count() !== count($roleIds)) {
            $errors['role_ids'] = ['Vai trò không tồn tại hoặc không hoạt động.'];
        }

        return $errors;
    }

    public function identityExists(string $email, ?string $employeeCode): bool
    {
        return User::query()->where('email', $email)
            ->when($employeeCode !== null, fn ($q) => $q->orWhere('employee_code', $employeeCode))
            ->exists();
    }

    public function createWithRoles(array $attributes, array $roleIds, string $actorId): User
    {
        $user = User::create($attributes);
        foreach ($roleIds as $roleId) {
            DB::table('user_role')->insert(['user_id' => $user->id, 'role_id' => $roleId, 'granted_by' => $actorId]);
        }

        return $user->refresh();
    }
}
