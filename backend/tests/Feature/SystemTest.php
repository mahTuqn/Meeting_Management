<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\DB;
use PDOException;
use Tests\TestCase;

class SystemTest extends TestCase
{
    public function test_health_checks_the_database(): void
    {
        DB::shouldReceive('select')->once()->with('SELECT 1')->andReturn([]);

        $this->getJson('/api/v1/health')->assertOk()
            ->assertExactJson(['status' => 'ok', 'database' => 'connected']);
    }

    public function test_database_errors_do_not_expose_connection_details(): void
    {
        DB::shouldReceive('select')->once()->andThrow(new PDOException('internal error'));

        $this->getJson('/api/v1/health')->assertStatus(503)
            ->assertExactJson(['status' => 'degraded', 'database' => 'unavailable']);
    }

    public function test_schema_distinguishes_missing_tables_from_empty_ones(): void
    {
        DB::shouldReceive('select')->once()->andReturn([
            (object) ['table_name' => 'departments', 'column_count' => '7', 'fk_count' => '0'],
            (object) ['table_name' => 'unrelated', 'column_count' => 1, 'fk_count' => 0],
        ]);

        $response = $this->getJson('/api/v1/schema')->assertOk()->assertJsonCount(12, 'data');
        $tables = collect($response->json('data'))->keyBy('table');

        $this->assertSame(['columns' => 7, 'foreign_keys' => 0], $tables['departments']['actual']);
        $this->assertNull($tables['meetings']['actual']);
        $this->assertFalse($tables->has('unrelated'));
    }
}
