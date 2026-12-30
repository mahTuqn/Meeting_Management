<?php

namespace App\Services;

use App\Repositories\Contracts\SystemRepositoryInterface;

class SystemService
{
    public function __construct(private readonly SystemRepositoryInterface $repository) {}

    public function checkConnection(): void
    {
        $this->repository->checkConnection();
    }

    public function schema(): array
    {
        $actual = $this->repository->tableCounts();
        $tables = [];

        foreach (config('meeting.tables') as $table => $expected) {
            $tables[] = [
                'table' => $table,
                'name' => $expected['name'],
                'expected' => [
                    'columns' => $expected['columns'],
                    'foreign_keys' => $expected['foreign_keys'],
                ],
                'actual' => $actual[$table] ?? null,
            ];
        }

        return $tables;
    }
}
