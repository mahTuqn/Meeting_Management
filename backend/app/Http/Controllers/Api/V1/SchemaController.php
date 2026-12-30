<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\SystemService;
use Illuminate\Http\JsonResponse;
use PDOException;

class SchemaController extends Controller
{
    public function __construct(private readonly SystemService $service) {}

    public function __invoke(): JsonResponse
    {
        try {
            $tables = $this->service->schema();
        } catch (PDOException $exception) {
            report($exception);

            return response()->json(['message' => 'Không đọc được cấu trúc MySQL.'], 503);
        }

        return response()->json(['data' => $tables]);
    }
}
