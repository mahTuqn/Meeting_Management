$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw 'Docker CLI not found. Install and start Docker Desktop with Linux containers.'
    }

    function Invoke-MeetingCompose {
        & docker compose @args
        if ($LASTEXITCODE -ne 0) { throw "docker compose $args failed." }
    }

    Invoke-MeetingCompose config --quiet
    $binding = Invoke-MeetingCompose port frontend 5173
    $origin = "http://$($binding.Trim())"
    $health = Invoke-RestMethod "$origin/api/v1/health" -TimeoutSec 15
    if ($health.status -ne 'ok' -or $health.database -ne 'connected') {
        throw 'Check the API and MySQL connection.'
    }

    $tables = (Invoke-RestMethod "$origin/api/v1/schema" -TimeoutSec 15).data
    $columns = ($tables.expected | Measure-Object -Property columns -Sum).Sum
    $keys = ($tables.expected | Measure-Object -Property foreign_keys -Sum).Sum
    if ($tables.Count -ne 12 -or $columns -ne 124 -or $keys -ne 20) {
        throw 'Unexpected US31 data dictionary.'
    }
    $created = @($tables | Where-Object { $null -ne $_.actual }).Count
    Write-Host "Vite -> Laravel -> MySQL OK. Tables present: $created/12."
    Invoke-MeetingCompose exec -T backend composer test
    Invoke-MeetingCompose exec -T frontend npm test
    Invoke-MeetingCompose exec -T frontend npm run build
} finally {
    Pop-Location
}
