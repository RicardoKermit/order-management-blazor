param(
    [Parameter(Mandatory=$true)]
    [string]$RepositoryPath
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Split-Path -Parent $PSScriptRoot)).Path
$repo = (Resolve-Path -LiteralPath $RepositoryPath).Path
if ($repo -eq $root) { throw "Extract this package outside your existing repository." }
$gitRoot = & git -C $repo rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0) { throw "Target is not a Git repository." }
if ((Resolve-Path -LiteralPath $gitRoot).Path -ne $repo) { throw "Specify the Git repository root." }
if (!(Test-Path -LiteralPath (Join-Path $repo "OrdersWeb/OrdersWeb.csproj"))) { throw "Existing OrdersWeb project not found." }

$status = @(& git -C $repo status --porcelain --untracked-files=normal)
if ($LASTEXITCODE -ne 0 -or $status.Count -gt 0) {
    throw "Commit your current work before installing. The repository must be clean."
}
$branch = & git -C $repo branch --show-current
if ($LASTEXITCODE -ne 0 -or $branch -in @("main","master","")) {
    throw "Create and select a feature branch first."
}

$parent = Split-Path -Parent $repo
$id = [guid]::NewGuid().ToString("N").Substring(0,12)
$backup = Join-Path $parent ("OrdersWeb_before_v2_" + $id)
$staged = Join-Path $parent ("OrdersWeb_v2_staged_" + $id)
$target = Join-Path $repo "OrdersWeb"

& robocopy (Join-Path $root "OrdersWeb") $staged /E /XD bin obj .git .vs /XF .env "*.user" "*.dump" /R:1 /W:1 | Out-Null
if ($LASTEXITCODE -ge 8 -or !(Test-Path -LiteralPath (Join-Path $staged "OrdersWeb.csproj"))) {
    throw "Code staging failed. The existing project has not been changed."
}

Move-Item -LiteralPath $target -Destination $backup
try {
    Move-Item -LiteralPath $staged -Destination $target
}
catch {
    if (!(Test-Path -LiteralPath $target)) { Move-Item -LiteralPath $backup -Destination $target }
    throw
}
Write-Host "Previous application saved at: $backup"

$files = @(
    "db/init/04_complete_lab.sql",
    "db/migrations/04_complete_lab.sql",
    "db/tests/v2_smoke_test.sql",
    "scripts/Apply-Migration.ps1",
    "scripts/Test-Lab.ps1",
    "scripts/Install-ToRepository.ps1",
    "docs/TEST_PLAN.md",
    "README.md"
)
foreach ($file in $files) {
    $destination = Join-Path $repo $file
    New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root $file) -Destination $destination -Force
}
$ignore = Join-Path $repo ".gitignore"
$existing = if (Test-Path -LiteralPath $ignore) { @(Get-Content -LiteralPath $ignore) } else { @() }
foreach ($rule in @(".env","bin/","obj/",".vs/","*.user","*.dump","backups/")) {
    if ($existing -notcontains $rule) { Add-Content -LiteralPath $ignore -Value $rule }
}
Write-Host "Installation completed. Database and Docker configuration were not changed."
Write-Host "Review git status, build and test before committing."
