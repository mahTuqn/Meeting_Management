<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;
use PDOException;

class SystemController extends Controller
{
    public function health(): JsonResponse
    {
        try {
            DB::select('SELECT 1');
        } catch (PDOException $exception) {
            report($exception);

            return response()->json(['status' => 'degraded', 'database' => 'unavailable'], 503);
        }

        return response()->json(['status' => 'ok', 'database' => 'connected']);
    }

    public function schema(): JsonResponse
    {
        // Chỉ đọc siêu dữ liệu của schema đang kết nối, không đọc dữ liệu người dùng.
        try {
            $counts = DB::select(<<<'SQL'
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
        } catch (PDOException $exception) {
            report($exception);

            return response()->json(['message' => 'Không đọc được cấu trúc MySQL.'], 503);
        }

        $actual = collect($counts)->keyBy('table_name');
        $tables = [];

        foreach (config('meeting.tables') as $table => $expected) {
            $row = $actual->get($table);
            $tables[] = [
                'table' => $table,
                'name' => $expected['name'],
                'expected' => [
                    'columns' => $expected['columns'],
                    'foreign_keys' => $expected['foreign_keys'],
                ],
                'actual' => $row ? [
                    'columns' => (int) $row->column_count,
                    'foreign_keys' => (int) $row->fk_count,
                ] : null,
            ];
        }

        return response()->json(['data' => $tables]);
    }
}
