<?php

namespace App\Repositories\Contracts;

use App\Models\User;

interface UserRepositoryInterface
{
    public function profile(User $user): array;

    public function canManageUsers(User $user): bool;

    public function registrationReferenceErrors(string $departmentId, array $roleIds): array;

    public function identityExists(string $email, ?string $employeeCode): bool;

    public function createWithRoles(array $attributes, array $roleIds, string $actorId): User;
}
