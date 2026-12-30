<?php

namespace App\Repositories\Contracts;

interface SystemRepositoryInterface
{
    public function checkConnection(): void;

    /** @return array<string, array{columns: int, foreign_keys: int}> */
    public function tableCounts(): array;
}
