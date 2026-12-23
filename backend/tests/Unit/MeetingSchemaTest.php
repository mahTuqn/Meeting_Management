<?php

namespace Tests\Unit;

use PHPUnit\Framework\TestCase;

class MeetingSchemaTest extends TestCase
{
    public function test_dictionary_matches_sprint_one_totals(): void
    {
        $tables = (require __DIR__.'/../../config/meeting.php')['tables'];

        $this->assertCount(12, $tables);
        $this->assertSame(124, array_sum(array_column($tables, 'columns')));
        $this->assertSame(20, array_sum(array_column($tables, 'foreign_keys')));
    }
}
