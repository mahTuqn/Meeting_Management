<?php

namespace Tests\Feature\Api\V1;

use App\Models\User;
use App\Repositories\Contracts\UserRepositoryInterface;
use App\Support\Database\AuditContext;
use Illuminate\Contracts\Auth\UserProvider;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Illuminate\Routing\Middleware\ThrottleRequests;
use Mockery;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class AuthTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        // Keep the login rate limit from affecting independent scenarios.
        $this->withoutMiddleware(ThrottleRequests::class);
    }

    private function registration(): array
    {
        return [
            'full_name' => 'Nguyen Van A', 'email' => 'new@example.com',
            'password' => 'Password123!', 'password_confirmation' => 'Password123!',
            'department_id' => 'D001', 'employee_code' => 'NV001',
            'phone' => '0901234567', 'role_ids' => ['R001'],
        ];
    }

    private function registrationRepository(): \Mockery\MockInterface
    {
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('canManageUsers')->andReturnTrue();
        $this->app->instance(UserRepositoryInterface::class, $repo);

        return $repo;
    }

    public static function invalidRegistrationFields(): array
    {
        return [
            'missing name' => ['full_name', null],
            'missing email' => ['email', null],
            'invalid email' => ['email', 'invalid-email'],
            'missing password' => ['password', null],
            'missing department' => ['department_id', null],
            'long phone' => ['phone', str_repeat('1', 21)],
            'long employee code' => ['employee_code', str_repeat('A', 31)],
        ];
    }

    #[DataProvider('invalidRegistrationFields')]
    public function test_registration_rejects_invalid_fields(string $field, ?string $value): void
    {
        $this->registrationRepository();
        $data = $this->registration();
        if ($value === null) {
            unset($data[$field]);
        } else {
            $data[$field] = $value;
        }
        $this->actingAs($this->user(), 'web')->postJson('/api/v1/users', $data)
            ->assertUnprocessable()->assertJsonPath('success', false)
            ->assertJsonPath('error_code', 'VALIDATION_ERROR')->assertJsonValidationErrors($field);
    }

    public static function invalidReferences(): array
    {
        return [
            'department' => [['department_id' => ['Phòng ban không hợp lệ.']]],
            'roles' => [['role_ids' => ['Vai trò không hợp lệ.']]],
            'both' => [['department_id' => ['Phòng ban không hợp lệ.'], 'role_ids' => ['Vai trò không hợp lệ.']]],
        ];
    }

    #[DataProvider('invalidReferences')]
    public function test_registration_returns_reference_field_errors(array $errors): void
    {
        $repo = $this->registrationRepository();
        $repo->shouldReceive('identityExists')->andReturnFalse();
        $repo->shouldReceive('registrationReferenceErrors')->with('D001', ['R001'])->andReturn($errors);
        $this->actingAs($this->user(), 'web')->postJson('/api/v1/users', $this->registration())
            ->assertUnprocessable()->assertJsonPath('error_code', 'VALIDATION_ERROR')
            ->assertJsonPath('errors', $errors);
    }

    public static function duplicateIdentities(): array
    {
        return [
            'email' => ['email'],
            'employee_code' => ['employee_code'],
        ];
    }

    #[DataProvider('duplicateIdentities')]
    public function test_duplicate_identity_returns_conflict(string $field): void
    {
        $repo = $this->registrationRepository();
        $data = $this->registration();
        if ($field === 'email') {
            $data['employee_code'] = null;
        }
        $repo->shouldReceive('identityExists')->with($data['email'], $data['employee_code'])->andReturnTrue();
        $this->actingAs($this->user(), 'web')->postJson('/api/v1/users', $data)
            ->assertConflict()->assertJsonPath('error_code', 'USER_ALREADY_EXISTS');
    }

    public function test_registration_requires_matching_password_confirmation(): void
    {
        $repo = $this->registrationRepository();
        $repo->shouldReceive('identityExists')->andReturnFalse();
        $repo->shouldReceive('registrationReferenceErrors')->andReturn([]);
        $repo->shouldReceive('createWithRoles')->andReturn($this->user());
        $repo->shouldReceive('profile')->andReturn(['id' => 'U001']);
        $audit = Mockery::mock(AuditContext::class);
        $audit->shouldReceive('run')->andReturnUsing(fn ($id, $reason, $operation) => $operation());
        $this->app->instance(AuditContext::class, $audit);
        $data = $this->registration();
        $data['password_confirmation'] = 'Different123!';
        $this->actingAs($this->user(), 'web')->postJson('/api/v1/users', $data)
            ->assertUnprocessable()->assertJsonValidationErrors('password');
    }

    public function test_password_is_hashed_by_the_user_model(): void
    {
        $user = new User(['password' => 'Password123!']);
        $this->assertNotSame('Password123!', $user->password);
        $this->assertTrue(Hash::check('Password123!', $user->password));
        $this->assertArrayNotHasKey('password', $user->toArray());
        $this->assertArrayNotHasKey('remember_token', $user->toArray());
    }

    public function test_inactive_account_cannot_login(): void
    {
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturn($this->user('inactive'));
        $provider->shouldReceive('validateCredentials')->once()->andReturnTrue();
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);
        $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'password'])
            ->assertForbidden()->assertJsonPath('error_code', 'ACCOUNT_INACTIVE');
        $this->assertGuest('web');
    }

    public function test_wrong_password_has_same_error_as_unknown_email(): void
    {
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->twice()->andReturn($this->user(), null);
        $provider->shouldReceive('validateCredentials')->once()->andReturnFalse();
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);
        $wrong = $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'wrong']);
        $unknown = $this->postJson('/api/v1/auth/login', ['email' => 'missing@example.com', 'password' => 'wrong']);
        $wrong->assertUnauthorized()->assertJsonPath('error_code', 'INVALID_CREDENTIALS');
        $unknown->assertUnauthorized()->assertExactJson($wrong->json());
    }

    public function test_me_rejects_invalid_bearer_token(): void
    {
        $this->withToken('invalid-token')->getJson('/api/v1/auth/me')
            ->assertUnauthorized()->assertJsonPath('error_code', 'UNAUTHENTICATED');
    }

    public function test_logout_rejects_invalid_bearer_token(): void
    {
        $this->withToken('invalid-token')->postJson('/api/v1/auth/logout')
            ->assertUnauthorized()->assertJsonPath('error_code', 'UNAUTHENTICATED');
    }

    public function test_missing_session_cannot_read_profile_or_logout(): void
    {
        $this->getJson('/api/v1/auth/me')->assertUnauthorized()->assertJsonPath('error_code', 'UNAUTHENTICATED');
        $this->postJson('/api/v1/auth/logout')->assertUnauthorized()->assertJsonPath('error_code', 'UNAUTHENTICATED');
    }

    public function test_me_returns_profile_without_secrets(): void
    {
        $user = $this->user();
        $repo = $this->registrationRepository();
        $repo->shouldReceive('profile')->with($user)->andReturn([
            'id' => 'U001', 'full_name' => 'Admin', 'email' => 'admin@example.com', 'status' => 'active',
        ]);
        $this->actingAs($user, 'web')->getJson('/api/v1/auth/me')->assertOk()
            ->assertJsonPath('data.id', 'U001')->assertJsonMissingPath('data.password')
            ->assertJsonMissingPath('data.remember_token');
    }

    public function test_logout_invalidates_the_previous_session_cookie(): void
    {
        $user = $this->user();
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturn($user);
        $provider->shouldReceive('validateCredentials')->once()->andReturnTrue();
        $provider->shouldReceive('retrieveById')->andReturn($user);
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('profile')->andReturn(['id' => 'U001']);
        $this->app->instance(UserRepositoryInterface::class, $repo);

        $login = $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'password'])
            ->assertOk();
        $cookieName = config('session.cookie');
        $cookie = $login->getCookie($cookieName, false)->getValue();
        $this->withCredentials()->withUnencryptedCookie($cookieName, $cookie);
        Auth::forgetGuards();
        $this->getJson('/api/v1/auth/me')->assertOk();
        Auth::forgetGuards();
        $this->postJson('/api/v1/auth/logout')->assertOk();
        Auth::forgetGuards();
        $this->getJson('/api/v1/auth/me')->assertUnauthorized();
    }

    public function test_expired_session_cannot_read_profile(): void
    {
        $user = $this->user();
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturn($user);
        $provider->shouldReceive('validateCredentials')->once()->andReturnTrue();
        $provider->shouldReceive('retrieveById')->andReturn($user);
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('profile')->andReturn(['id' => 'U001']);
        $this->app->instance(UserRepositoryInterface::class, $repo);

        $login = $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'password'])
            ->assertOk();
        $cookieName = config('session.cookie');
        $cookie = $login->getCookie($cookieName, false)->getValue();
        $this->travel((int) config('session.lifetime') + 1)->minutes();
        // Each HTTP request normally starts with a fresh in-memory session store.
        session()->flush();
        Auth::forgetGuards();
        $this->withCredentials()->withUnencryptedCookie($cookieName, $cookie)
            ->getJson('/api/v1/auth/me')->assertUnauthorized();
    }

    public function test_registration_persists_hash_and_role_on_mysql(): void
    {
        if (getenv('AUTH_DB_TESTS') !== '1') {
            $this->markTestSkipped('Set AUTH_DB_TESTS=1 to test against the isolated MySQL test database.');
        }

        $database = DB::selectOne('SELECT DATABASE() AS name')->name;
        $this->assertSame('meeting_management_test', $database);
        foreach (['users', 'departments', 'roles', 'user_role'] as $table) {
            if (! Schema::hasTable($table)) {
                $this->markTestSkipped("The isolated test database is missing the {$table} table.");
            }
        }
        $adminId = DB::table('users as u')->join('user_role as ur', 'ur.user_id', '=', 'u.id')
            ->join('roles as r', 'r.id', '=', 'ur.role_id')->where('u.status', 'active')
            ->where('r.status', 'active')->where('r.can_manage_users', 1)->value('u.id');
        $department = DB::table('departments')->where('status', 'active')->value('id');
        $role = DB::table('roles')->where('status', 'active')->value('id');
        if (! $adminId || ! $department || ! $role) {
            $this->markTestSkipped('The test database needs an active manager, department and role.');
        }

        DB::beginTransaction();
        try {
            $data = $this->registration();
            $data['email'] = 'qa-'.bin2hex(random_bytes(8)).'@example.com';
            $data['employee_code'] = null;
            $data['department_id'] = $department;
            $data['role_ids'] = [$role];
            $response = $this->actingAs(User::findOrFail($adminId), 'web')
                ->postJson('/api/v1/users', $data)->assertCreated()
                ->assertJsonMissingPath('data.password')->assertJsonMissingPath('data.remember_token');
            $id = $response->json('data.id');
            $stored = DB::table('users')->where('id', $id)->first();
            $this->assertNotSame($data['password'], $stored->password);
            $this->assertTrue(Hash::check($data['password'], $stored->password));
            $this->assertSame('active', $stored->status);
            $this->assertTrue(DB::table('user_role')->where('user_id', $id)
                ->where('role_id', $role)->where('granted_by', $adminId)->exists());
        } finally {
            DB::rollBack();
        }
    }
    private function user(string $status = 'active'): User
    {
        return (new User)->forceFill(['id' => 'U001', 'email' => 'admin@example.com', 'status' => $status]);
    }

    public function test_login_and_logout_use_a_session(): void
    {
        $user = $this->user();
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturn($user);
        $provider->shouldReceive('validateCredentials')->once()->andReturnTrue();
        $provider->shouldReceive('retrieveById')->andReturn($user);
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('profile')->once()->with($user)->andReturn(['id' => 'U001']);
        $this->app->instance(UserRepositoryInterface::class, $repo);

        $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'password'])
            ->assertOk()->assertJsonPath('data.id', 'U001');
        $this->assertAuthenticatedAs($user, 'web');
        $this->postJson('/api/v1/auth/logout')->assertOk()->assertJsonPath('success', true);
        $this->assertGuest('web');
    }

    public function test_guest_cannot_register_or_read_profile(): void
    {
        $this->postJson('/api/v1/users', [])->assertUnauthorized()->assertJsonPath('error_code', 'UNAUTHENTICATED');
        $this->getJson('/api/v1/auth/me')->assertUnauthorized();
    }

    public function test_locked_account_cannot_login(): void
    {
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturn($this->user('locked'));
        $provider->shouldReceive('validateCredentials')->once()->andReturnTrue();
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);

        $this->postJson('/api/v1/auth/login', ['email' => 'admin@example.com', 'password' => 'password'])
            ->assertForbidden()->assertJsonPath('error_code', 'ACCOUNT_LOCKED');
        $this->assertGuest('web');
    }

    public function test_invalid_credentials_do_not_create_a_session(): void
    {
        $provider = Mockery::mock(UserProvider::class);
        $provider->shouldReceive('retrieveByCredentials')->once()->andReturnNull();
        Auth::provider('test-users', fn () => $provider);
        config(['auth.providers.users.driver' => 'test-users']);

        $this->postJson('/api/v1/auth/login', ['email' => 'unknown@example.com', 'password' => 'password'])
            ->assertUnauthorized()->assertJsonPath('error_code', 'INVALID_CREDENTIALS');
        $this->assertGuest('web');
    }

    public function test_login_validation_has_standard_error_shape(): void
    {
        $this->postJson('/api/v1/auth/login', [])->assertUnprocessable()
            ->assertJsonPath('error_code', 'VALIDATION_ERROR')->assertJsonStructure(['errors' => ['email', 'password']]);
    }

    public function test_non_admin_cannot_register(): void
    {
        $user = $this->user();
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('canManageUsers')->once()->with($user)->andReturnFalse();
        $this->app->instance(UserRepositoryInterface::class, $repo);
        $this->actingAs($user, 'web')->postJson('/api/v1/users', [
            'full_name' => 'New User', 'email' => 'new@example.com', 'password' => 'password123',
            'password_confirmation' => 'password123',
            'department_id' => 'D001', 'role_ids' => ['R001'],
        ])->assertForbidden()->assertJsonPath('error_code', 'FORBIDDEN');
    }

    public function test_admin_can_register_with_roles_in_audited_transaction(): void
    {
        $actor = $this->user();
        $created = (new User)->forceFill(['id' => 'U002']);
        $repo = Mockery::mock(UserRepositoryInterface::class);
        $repo->shouldReceive('canManageUsers')->once()->andReturnTrue();
        $repo->shouldReceive('identityExists')->once()->andReturnFalse();
        $repo->shouldReceive('registrationReferenceErrors')->once()->andReturn([]);
        $repo->shouldReceive('createWithRoles')->once()->withArgs(function ($attributes, $roles, $actorId) {
            return strlen($attributes['id']) === 25 && $roles === ['R001'] && $actorId === 'U001';
        })->andReturn($created);
        $repo->shouldReceive('profile')->once()->with($created)->andReturn(['id' => 'U002']);
        $audit = Mockery::mock(AuditContext::class);
        $audit->shouldReceive('run')->once()->andReturnUsing(fn ($id, $reason, $operation) => $operation());
        $this->app->instance(UserRepositoryInterface::class, $repo);
        $this->app->instance(AuditContext::class, $audit);
        $this->actingAs($actor, 'web')->postJson('/api/v1/users', [
            'full_name' => 'New User', 'email' => 'new@example.com', 'password' => 'password123',
            'password_confirmation' => 'password123',
            'department_id' => 'D001', 'role_ids' => ['R001'],
        ])->assertCreated()->assertJsonPath('data.id', 'U002')->assertJsonMissingPath('data.password');
    }
}
