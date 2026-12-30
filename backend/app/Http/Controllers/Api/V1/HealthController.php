<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Services\SystemService;
use Illuminate\Http\JsonResponse;
use PDOException;

class HealthController extends Controller
{
    public function __construct(private readonly SystemService $service) {}

    public function __invoke(): JsonResponse
    {
        try {
            $this->service->checkConnection();
        } catch (PDOException $exception) {
            report($exception);

            return response()->json(['status' => 'degraded', 'database' => 'unavailable'], 503);
        }

        return response()->json(['status' => 'ok', 'database' => 'connected']);
    }
}
