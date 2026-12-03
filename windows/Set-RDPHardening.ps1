<#
.SYNOPSIS
Enforces RDP hardening (NLA, encryption, timeouts).
#>
param(
    [switch]$DryRun,
    [switch]$Apply
)

if (-not $DryRun -and -not $Apply) {
    throw "Specify -DryRun or -Apply"
}

function Backup-RegistryKey {
    param([string]$RegPath, [string]$BackupDir)
    if (-not (Test-Path $BackupDir)) {
        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
    }
    $safeName = $RegPath -replace '[\\:]', '_'
    $backupFile = Join-Path $BackupDir "$safeName.reg"
    reg export "$RegPath" "$backupFile" /y | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[OK] Backed up $RegPath to $backupFile" -ForegroundColor Green
    } else {
        Write-Warning "Failed to backup $RegPath"
    }
}

$BackupDir = "$env:ProgramData\hardening-backup\$(Get-Date -Format 'yyyyMMdd-HHmmss')"
$RdpPath = "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp"

if ($DryRun) {
    Write-Host "[DryRun] Would enforce RDP NLA and High encryption." -ForegroundColor Cyan
    Write-Host "Would backup registry to $BackupDir"
    return
}

if ($Apply) {
    # 1. Backup
    Backup-RegistryKey -RegPath $RdpPath -BackupDir $BackupDir

    # 2. Apply
    Write-Host "Applying RDP hardening..." -ForegroundColor Yellow
    Set-ItemProperty -Path $RdpPath -Name "UserAuthentication" -Value 1 # NLA
    Set-ItemProperty -Path $RdpPath -Name "MinEncryptionLevel" -Value 3 # High
    Set-ItemProperty -Path $RdpPath -Name "fEnableWinStation" -Value 1
    
    # 3. Verify
    $nla = (Get-ItemProperty -Path $RdpPath -Name "UserAuthentication").UserAuthentication
    $enc = (Get-ItemProperty -Path $RdpPath -Name "MinEncryptionLevel").MinEncryptionLevel
    
    if ($nla -ne 1 -or $enc -ne 3) {
        Write-Error "CRITICAL: RDP hardening failed to apply!"
        exit 1
    }
    Write-Host "[OK] RDP hardening applied and verified." -ForegroundColor Green
}
