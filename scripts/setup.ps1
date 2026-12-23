$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'

function New-MeetingSecret {
    $bytes = New-Object byte[] 32
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($bytes)
        return [Convert]::ToBase64String($bytes)
    } finally {
        $generator.Dispose()
    }
}

if (Test-Path -LiteralPath $envFile) {
    Write-Host 'Keeping existing .env'
    return
}

$template = [IO.File]::ReadAllText((Join-Path $root '.env.example'))
$values = @{
    APP_KEY = 'base64:' + (New-MeetingSecret)
    DB_PASSWORD = New-MeetingSecret
    MYSQL_ROOT_PASSWORD = New-MeetingSecret
}
foreach ($key in $values.Keys) {
    $template = $template -replace "(?m)^${key}=(?=\r?$)", ($key + '=' + $values[$key])
}
$stream = [IO.File]::Open($envFile, [IO.FileMode]::CreateNew)
try {
    $content = [Text.Encoding]::UTF8.GetBytes($template)
    $stream.Write($content, 0, $content.Length)
} finally {
    $stream.Dispose()
}
Write-Host 'Local .env created. Start with: docker compose up --build'
