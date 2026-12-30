<?php

namespace App\Models;

use Illuminate\Foundation\Auth\User as Authenticatable;

class User extends Authenticatable
{
    public $incrementing = false;

    protected $keyType = 'string';

    protected $rememberTokenName = null;

    protected $fillable = ['id', 'employee_code', 'full_name', 'email', 'password', 'phone', 'avatar_url', 'department_id'];

    protected $hidden = ['password'];

    protected function casts(): array
    {
        return ['password' => 'hashed'];
    }
}
