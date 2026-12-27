# =============================================================================
# Post-Deployment Smoke Test Suite (PowerShell Edition for Windows)
# =============================================================================
# Usage:
#   .\tests\smoke\smoke-test.ps1 -BaseUrl "https://<cloudfront-domain>"
# =============================================================================
param(
    [Parameter(Mandatory = $true)]
    [string]$BaseUrl
)

$ErrorActionPreference = "Stop"
$BaseUrl = $BaseUrl.TrimEnd("/")
$Passed = 0
$Failed = 0

function Check([string]$Name, [scriptblock]$Assertion) {
    try {
        if (& $Assertion) {
            Write-Host "  [PASS] $Name" -ForegroundColor Green
            $script:Passed++
        } else {
            Write-Host "  [FAIL] $Name" -ForegroundColor Red
            $script:Failed++
        }
    } catch {
        Write-Host "  [FAIL] $Name ($($_.Exception.Message))" -ForegroundColor Red
        $script:Failed++
    }
}

Write-Host "============================================================"
Write-Host "Running TicketDesk smoke tests against: $BaseUrl"
Write-Host "============================================================"

$html = (Invoke-WebRequest -Uri "$BaseUrl/" -UseBasicParsing -TimeoutSec 15).Content
Check "Frontend / serves React SPA HTML" { $html -match '<div id="root"></div>' }

$health = Invoke-RestMethod -Uri "$BaseUrl/api/health" -TimeoutSec 15
Check "GET /api/health returns status=UP and database=UP" { $health.status -eq "UP" -and $health.database -eq "UP" }

$dash = Invoke-RestMethod -Uri "$BaseUrl/api/dashboard" -TimeoutSec 15
Check "GET /api/dashboard contains status & priority groups" { $null -ne $dash.byStatus.OPEN -and $null -ne $dash.byPriority.HIGH }

$created = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/tickets" -ContentType "application/json" `
    -Body '{"title":"Smoke test ticket","description":"Automated verification","category":"Cloud / AWS","priority":"LOW"}'
Check "POST /api/tickets creates ticket" { $null -ne $created.id }

$list = Invoke-RestMethod -Uri "$BaseUrl/api/tickets?status=OPEN&priority=LOW"
Check "GET /api/tickets filters find created ticket" { ($list | Where-Object { $_.id -eq $created.id }).Count -ge 1 }

$detail = Invoke-RestMethod -Uri "$BaseUrl/api/tickets/$($created.id)"
Check "GET /api/tickets/{id} returns detail" { $detail.id -eq $created.id }

$patched = Invoke-RestMethod -Method Patch -Uri "$BaseUrl/api/tickets/$($created.id)/status" -ContentType "application/json" `
    -Body '{"status":"RESOLVED"}'
Check "PATCH /api/tickets/{id}/status updates status" { $patched.status -eq "RESOLVED" }

$comment = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/tickets/$($created.id)/comments" -ContentType "application/json" `
    -Body '{"authorName":"SmokeBot","body":"Smoke test note verified"}'
Check "POST /api/tickets/{id}/comments creates note" { $null -ne $comment.id }

$presign = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/tickets/$($created.id)/attachments/presign" -ContentType "application/json" `
    -Body '{"filename":"smoke.png","contentType":"image/png","fileSize":1024}'
Check "POST /api/tickets/{id}/attachments/presign returns HTTPS S3 URL" { $presign.uploadUrl -match '^https://.*\.amazonaws\.com/' }

# Close smoke ticket cleanly
Invoke-RestMethod -Method Patch -Uri "$BaseUrl/api/tickets/$($created.id)/status" -ContentType "application/json" `
    -Body '{"status":"CLOSED"}' | Out-Null

Write-Host "============================================================"
Write-Host "Smoke Test Summary: $Passed passed, $Failed failed"
Write-Host "============================================================"

if ($Failed -gt 0) { exit 1 }
