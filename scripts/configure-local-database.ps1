#requires -Version 7.0
# Generate Flutter settings for the running local Supabase stack.
[CmdletBinding()]
param(
    [switch]$AndroidEmulator,
    [switch]$SeedDemo
)

$ErrorActionPreference = 'Stop'
$projectDirectory = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $projectDirectory
try {
    $statusLines = & npx supabase status --output env 2>$null
    if ($LASTEXITCODE -ne 0) {
        throw 'Start the local database with npx supabase start first.'
    }
    $settings = @{}
    foreach ($line in $statusLines) {
        if ($line -match '^([A-Z][A-Z0-9_]*)=(.*)$') {
            $settings[$Matches[1]] = $Matches[2].Trim('"')
        }
    }

    $apiUrl = $settings['API_URL']
    $publicKey = $settings['PUBLISHABLE_KEY'] ?? $settings['ANON_KEY']
    if ([string]::IsNullOrWhiteSpace($apiUrl) -or [string]::IsNullOrWhiteSpace($publicKey)) {
        throw 'The Supabase CLI did not report a local API URL and publishable key.'
    }
    $apiUri = [Uri]$apiUrl
    if ($apiUri.Scheme -ne 'http' -or $apiUri.Host -notin @('localhost', '127.0.0.1')) {
        throw 'This script accepts only the local Supabase CLI endpoint.'
    }

    if ($SeedDemo) {
        $adminKey = $settings['SERVICE_ROLE_KEY'] ?? $settings['SECRET_KEY']
        if ([string]::IsNullOrWhiteSpace($adminKey)) {
            throw 'The local Supabase CLI did not report an admin key.'
        }
        $adminHeaders = @{ apikey = $adminKey; Authorization = "Bearer $adminKey" }
        foreach ($email in @('officer@demo.kh', 'manager@demo.kh')) {
            $request = @{
                email = $email
                password = 'demo1234'
                email_confirm = $true
            } | ConvertTo-Json -Compress
            $result = Invoke-RestMethod -Uri "$($apiUrl.TrimEnd('/'))/auth/v1/admin/users" `
                -Headers $adminHeaders -Method Post -ContentType 'application/json' `
                -Body $request -MaximumRedirection 0 -SkipHttpErrorCheck -StatusCodeVariable authStatus
            if ($authStatus -ge 400 -and $result.error_code -notin @('email_exists', 'user_already_exists')) {
                throw "Could not create local demo account $email (HTTP $authStatus)."
            }
        }
        Get-Content -LiteralPath 'supabase/seed.sql' -Raw -Encoding utf8 |
            docker exec -i supabase_db_loan_plan psql -X --username=postgres --dbname=postgres `
                --set=ON_ERROR_STOP=1 --single-transaction --file=-
        if ($LASTEXITCODE -ne 0) {
            throw 'The demo portfolio could not be created.'
        }
    }

    $flutterUrl = [UriBuilder]::new($apiUri)
    if ($AndroidEmulator) { $flutterUrl.Host = '10.0.2.2' }
    $filename = if ($AndroidEmulator) { 'env/local-android.json' } else { 'env/local.json' }
    $absolutePath = Join-Path $projectDirectory $filename
    $config = [ordered]@{}
    if (Test-Path -LiteralPath $absolutePath) {
        $config = Get-Content -LiteralPath $absolutePath -Raw | ConvertFrom-Json -AsHashtable
    }
    $config['APP_ENV'] = 'local'
    $config['SUPABASE_URL'] = $flutterUrl.Uri.AbsoluteUri.TrimEnd('/')
    $config['SUPABASE_PUBLISHABLE_KEY'] = $publicKey
    $config['GOOGLE_MAPS_API_KEY'] ??= ''
    [IO.File]::WriteAllText($absolutePath, ($config | ConvertTo-Json) + [Environment]::NewLine)
    Write-Output "Created $filename for $($config['SUPABASE_URL'])."
    if ($SeedDemo) {
        Write-Output 'Local demo accounts: officer@demo.kh and manager@demo.kh (password demo1234 for newly created accounts).'
    }
}
finally {
    Pop-Location
}
