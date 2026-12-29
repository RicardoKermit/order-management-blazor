param(
    [string]$Container = "orders-demo-postgres",
    [string]$Database = "orders_lab",
    [string]$User = "orders_user"
)

$ErrorActionPreference = "Stop"
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$root = Split-Path -Parent $PSScriptRoot
$migration = Join-Path $root "db/migrations/04_complete_lab.sql"
if (!(Test-Path -LiteralPath $migration)) { throw "Migration file not found." }

$running = & docker inspect --format '{{.State.Running}}' $Container
if ($LASTEXITCODE -ne 0 -or $running -ne "true") { throw "PostgreSQL container is not running." }

$backupFolder = Join-Path $root "backups"
New-Item -ItemType Directory -Path $backupFolder -Force | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$remote = "/tmp/orders_lab_v2_" + [guid]::NewGuid().ToString("N") + ".dump"
$backup = Join-Path $backupFolder ("orders_lab_before_v2_" + $stamp + ".dump")

try {
    & docker exec $Container pg_dump -U $User -d $Database -Fc -f $remote
    if ($LASTEXITCODE -ne 0) { throw "Database backup failed. Migration was not applied." }
    & docker cp ("${Container}:${remote}") $backup
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $backup) -or (Get-Item $backup).Length -le 0) {
        throw "Backup copy failed. Migration was not applied."
    }
    & docker exec $Container pg_restore --list $remote | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Backup validation failed. Migration was not applied." }
    Write-Host "Database backup: $backup"
    Get-Content -LiteralPath $migration -Raw -Encoding UTF8 |
        & docker exec -i $Container psql -X -U $User -d $Database -v ON_ERROR_STOP=1
    if ($LASTEXITCODE -ne 0) { throw "Migration failed. Check the PostgreSQL error above." }
    Write-Host "Migration completed. Existing data was preserved."
}
finally {
    & docker exec $Container rm -f $remote | Out-Null
}
