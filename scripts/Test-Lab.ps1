param(
    [string]$Container = "orders-demo-postgres",
    [string]$User = "orders_user",
    [switch]$KeepDatabase
)

$ErrorActionPreference = "Stop"
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$root = Split-Path -Parent $PSScriptRoot
$db = "orders_lab_test_" + [guid]::NewGuid().ToString("N").Substring(0,12)
$created = $false

function Invoke-Sql([string]$Database, [string]$Sql) {
    $result = @($Sql | & docker exec -i $Container psql -X -At -U $User -d $Database -v ON_ERROR_STOP=1)
    if ($LASTEXITCODE -ne 0) { throw "SQL failed in $Database." }
    return $result
}

function Invoke-Parallel([string]$First, [string]$Second) {
    $jobs = @()
    try {
        foreach ($sql in @($First, $Second)) {
            $jobs += Start-Job -ArgumentList $Container,$User,$db,$sql -ScriptBlock {
                param($c,$u,$d,$s)
                $ErrorActionPreference = "Continue"
                $OutputEncoding = New-Object System.Text.UTF8Encoding($false)
                $transaction = "BEGIN; " + $s + "`nSELECT pg_sleep(2); COMMIT;"
                $output = @($transaction | & docker exec -i $c psql -X -qAt -U $u -d $d -v ON_ERROR_STOP=1 2>&1)
                [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = (($output | ForEach-Object { "$_" }) -join "`n") }
            }
        }
        $jobs | Wait-Job | Out-Null
        $results = @($jobs | ForEach-Object { Receive-Job -Job $_ })
        if ($results.Count -ne 2) { throw "Parallel test did not return 2 results." }
        return $results
    }
    finally {
        if ($jobs.Count -gt 0) { $jobs | Remove-Job -Force }
    }
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
}

try {
    Invoke-Sql "postgres" "CREATE DATABASE $db;" | Out-Null
    $created = $true
    Write-Host "Disposable database: $db"

    Get-ChildItem (Join-Path $root "db/init") -Filter "*.sql" -File |
        Sort-Object Name | ForEach-Object {
            Write-Host "Loading $($_.Name)"
            Invoke-Sql $db (Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8) | Out-Null
        }

    Invoke-Sql $db (Get-Content -LiteralPath (Join-Path $root "db/tests/v2_smoke_test.sql") -Raw -Encoding UTF8) | Out-Null
    Write-Host "PASS: transactional smoke test"

    $create = @"
SELECT app.create_order(1,0,CURRENT_DATE,1,jsonb_build_array(
    jsonb_build_object('ref','DEMO-0001','quantity',1,'manual_price',10,
                       'expected_price',10,'expected_origin','Manual')));
"@
    $result = @(Invoke-Parallel $create $create)
    Assert-True (@($result | Where-Object ExitCode -eq 0).Count -eq 2) "Concurrent order creation failed."
    $a = $result[0].Output.Trim()
    $b = $result[1].Output.Trim()
    Assert-True ($a -match '^BO[0-9a-f]{23}$' -and $b -match '^BO[0-9a-f]{23}$' -and $a -ne $b) "Unexpected order stamps."
    $distinct = [int]((Invoke-Sql $db "SELECT COUNT(DISTINCT obrano) FROM phc.bo WHERE bostamp IN ('$a','$b');") -join "")
    Assert-True ($distinct -eq 2) "Duplicate order numbers."
    Write-Host "PASS: concurrent order numbering"

    $line = ((Invoke-Sql $db "SELECT bistamp FROM phc.bi WHERE bostamp='$a';") -join "").Trim()
    Assert-True ($line -match '^BI[0-9a-f]{23}$') "Unexpected line stamp."
    $pick = "SELECT app.pick_line('$line',1,1);"
    $result = @(Invoke-Parallel $pick $pick)
    Assert-True (@($result | Where-Object ExitCode -eq 0).Count -eq 1) "Concurrent picking did not reject an excess operation."
    Assert-True (@($result | Where-Object { $_.ExitCode -ne 0 -and $_.Output -match 'Pick quantity outside allowed range' }).Count -eq 1) "Unexpected pick error."
    $picked = (Invoke-Sql $db "SELECT picked FROM app.v_order_lines WHERE bistamp='$line';") -join ""
    Assert-True ($picked -match '^1(\.0+)?$') "Unexpected picked quantity."
    Write-Host "PASS: concurrent picking limit"

    $release = "SELECT app.release_line('$line',1,1);"
    $result = @(Invoke-Parallel $release $release)
    Assert-True (@($result | Where-Object ExitCode -eq 0).Count -eq 1) "Concurrent release did not reject an excess operation."
    Assert-True (@($result | Where-Object { $_.ExitCode -ne 0 -and $_.Output -match 'Release exceeds prepared quantity' }).Count -eq 1) "Unexpected release error."
    $released = (Invoke-Sql $db "SELECT released FROM app.v_order_lines WHERE bistamp='$line';") -join ""
    Assert-True ($released -match '^1(\.0+)?$') "Unexpected released quantity."
    Write-Host "PASS: concurrent release limit"

    $secondLine = ((Invoke-Sql $db "SELECT bistamp FROM phc.bi WHERE bostamp='$b';") -join "").Trim()
    Assert-True ($secondLine -match '^BI[0-9a-f]{23}$') "Unexpected second line stamp."
    $result = @(Invoke-Parallel "SELECT app.close_order('$b',1,'Concurrency test');" "SELECT app.pick_line('$secondLine',1,1);")
    Assert-True ($result[0].ExitCode -eq 0) "Concurrent close failed."
    Assert-True ($result[1].ExitCode -eq 0 -or $result[1].Output -match 'Order is closed') "Unexpected close/pick result."
    $closed = (Invoke-Sql $db "SELECT fechada FROM phc.bo WHERE bostamp='$b';") -join ""
    Assert-True ($closed -eq 't') "Order was not closed."
    $mismatch = (Invoke-Sql $db "SELECT COUNT(*) FROM phc.st s LEFT JOIN (SELECT ref,SUM(rescli) total FROM phc.sa GROUP BY ref) w ON w.ref=s.ref WHERE s.qttcli<>COALESCE(w.total,0);") -join ""
    Assert-True ($mismatch -eq '0') "Reservations are inconsistent."
    Write-Host "PASS: concurrent closure and reservation consistency"
    Write-Host "ALL LAB TESTS PASSED"
}
finally {
    if ($created -and !$KeepDatabase) {
        Invoke-Sql "postgres" "DROP DATABASE $db WITH (FORCE);" | Out-Null
        Write-Host "Disposable database removed."
    } elseif ($created) {
        Write-Host "Disposable database retained: $db"
    }
}
