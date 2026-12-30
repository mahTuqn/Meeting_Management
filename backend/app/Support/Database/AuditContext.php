<?php

namespace App\Support\Database;

use Closure;
use Illuminate\Support\Facades\DB;

class AuditContext
{
    public function run(string $actorId, ?string $reason, Closure $operation): mixed
    {
        try {
            DB::statement('SET @audit_v4_actor = ?, @audit_v4_reason = ?', [$actorId, $reason]);

            return DB::transaction($operation);
        } finally {
            DB::statement('SET @audit_v4_actor = NULL, @audit_v4_reason = NULL');
        }
    }
}
