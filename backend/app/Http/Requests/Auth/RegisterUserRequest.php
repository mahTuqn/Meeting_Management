<?php

namespace App\Http\Requests\Auth;

use Illuminate\Foundation\Http\FormRequest;

class RegisterUserRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'employee_code' => ['nullable', 'string', 'max:30'],
            'full_name' => ['required', 'string', 'max:150'],
            'email' => ['required', 'string', 'email', 'max:255'],
            'password' => ['required', 'string', 'min:8', 'confirmed', function ($attribute, $value, $fail) {
                if (strlen($value) > 72) {
                    $fail('Mật khẩu không được vượt quá 72 byte.');
                }
            }],
            'phone' => ['nullable', 'string', 'max:20'],
            'department_id' => ['required', 'string', 'max:25'],
            'role_ids' => ['required', 'array', 'list', 'min:1', 'max:100'],
            'role_ids.*' => ['required', 'string', 'max:25', 'distinct'],
        ];
    }
}
