<?php

namespace App\Exceptions;

use RuntimeException;

class AuthOperationException extends RuntimeException
{
    public function __construct(public readonly string $errorCode, string $message, public readonly int $status, public readonly array $errors = [])
    {
        parent::__construct($message);
    }
}
