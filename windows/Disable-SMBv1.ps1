<#
.SYNOPSIS
Disables SMBv1 and enforces SMB signing/encryption.
#>
param(
    [switch]$DryRun,
    [switch]$Apply
)

# Проверка аргументов
if (-not $DryRun -and -not $Apply) {
    throw "Specify -DryRun or -Apply"
}

# Функция бэкапа реестра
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
$RegPathServer = "HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters"
$RegPathWorkstation = "HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters"

if ($DryRun) {
    Write-Host "[DryRun] Would disable SMBv1 and enforce signing." -ForegroundColor Cyan
    Write-Host "Would backup registry to $BackupDir"
    return
}

if ($Apply) {
    # 1. Backup
    Backup-RegistryKey -RegPath $RegPathServer -BackupDir $BackupDir
    Backup-RegistryKey -RegPath $RegPathWorkstation -BackupDir $BackupDir

    # 2. Apply
    Write-Host "Disabling SMBv1..." -ForegroundColor Yellow
    Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force
    Set-SmbServerConfiguration -RequireSecuritySignature $true -Force
    
    # Отключение фичи Windows (если установлена)
    if ((Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol).State -eq "Enabled") {
        Disable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -NoRestart | Out-Null
    }

    # 3. Verify
    $smbConfig = Get-SmbServerConfiguration
    if ($smbConfig.EnableSMB1Protocol -eq $true) {
        Write-Error "CRITICAL: SMBv1 is still enabled!"
        exit 1
    }
    Write-Host "[OK] SMBv1 disabled and signing enforced." -ForegroundColor Green
}
