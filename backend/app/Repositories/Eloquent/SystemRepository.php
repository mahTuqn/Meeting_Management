<?php

namespace App\Repositories\Eloquent;

use App\Repositories\Contracts\SystemRepositoryInterface;
use Illuminate\Support\Facades\DB;

class SystemRepository implements SystemRepositoryInterface
{
    public function checkConnection(): void
    {
        DB::select('SELECT 1');
    }

    public function tableCounts(): array
    {
        $rows = DB::select(<<<'SQL'
            SELECT t.TABLE_NAME AS table_name,
                   COUNT(*) AS column_count,
                   (SELECT COUNT(*)
                      FROM information_schema.TABLE_CONSTRAINTS k
                     WHERE k.TABLE_SCHEMA = t.TABLE_SCHEMA
                       AND k.TABLE_NAME = t.TABLE_NAME
                       AND k.CONSTRAINT_TYPE = 'FOREIGN KEY') AS fk_count
            FROM information_schema.TABLES t
            JOIN information_schema.COLUMNS c
              ON c.TABLE_SCHEMA = t.TABLE_SCHEMA AND c.TABLE_NAME = t.TABLE_NAME
            WHERE t.TABLE_SCHEMA = DATABASE() AND t.TABLE_TYPE = 'BASE TABLE'
            GROUP BY t.TABLE_SCHEMA, t.TABLE_NAME
            SQL);

        $counts = [];
        foreach ($rows as $row) {
            $counts[$row->table_name] = [
                'columns' => (int) $row->column_count,
                'foreign_keys' => (int) $row->fk_count,
            ];
        }

        return $counts;
    }
}
