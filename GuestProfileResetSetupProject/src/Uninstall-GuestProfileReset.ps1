param(
    [string]$GuestAccountName,
    [switch]$RemoveAutoLogon,
    [switch]$RemoveInstalledStartupScript
)

$ErrorActionPreference = "Continue"
$LogRoot = "C:\Temp\GuestProfileResetSetup"
$LogFile = Join-Path $LogRoot ("Uninstall_{0}.log" -f (Get-Date -Format "yyyyMMdd_HHmmss"))
$script:Failures = 0

New-Item -ItemType Directory -Path $LogRoot -Force | Out-Null

function Write-Log {
    param([string]$Level, [string]$Message)
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    $line | Tee-Object -FilePath $LogFile -Append
}
function Pass { param([string]$Message) Write-Log "PASS" $Message }
function Fail { param([string]$Message) $script:Failures++; Write-Log "FAIL" $Message }
function Info { param([string]$Message) Write-Log "INFO" $Message }

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Fail "Uninstall must be run as Administrator."
    exit 1
}
Pass "Administrator rights confirmed."

if ([string]::IsNullOrWhiteSpace($GuestAccountName)) {
    $entered = Read-Host "Guest account name associated with this setup [History]"
    if ([string]::IsNullOrWhiteSpace($entered)) { $GuestAccountName = "History" } else { $GuestAccountName = $entered.Trim() }
}

$confirm = Read-Host "Remove Guest Profile Reset startup configuration for '$GuestAccountName'? This will not delete the account. [Y/N]"
if ($confirm -notmatch '^(Y|YES)$') {
    Info "Uninstall cancelled by user."
    exit 0
}

Remove-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\Scripts\Startup\0" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Scripts\Startup\0" -Recurse -Force -ErrorAction SilentlyContinue
Pass "Removed Local Group Policy startup script registry entries."

$scriptsIni = "$env:SystemRoot\System32\GroupPolicy\Machine\Scripts\Startup\scripts.ini"
Remove-Item -LiteralPath $scriptsIni -Force -ErrorAction SilentlyContinue
Pass "Removed Local Group Policy startup scripts.ini if present."

if (-not $RemoveInstalledStartupScript.IsPresent) {
    $removeScriptAnswer = Read-Host "Delete C:\Temp\ResetGuestProfileStartup.cmd? [Y/N]"
    if ($removeScriptAnswer -match '^(Y|YES)$') { $RemoveInstalledStartupScript = $true }
}
if ($RemoveInstalledStartupScript) {
    Remove-Item -LiteralPath "C:\Temp\ResetGuestProfileStartup.cmd" -Force -ErrorAction SilentlyContinue
    Pass "Removed installed startup script."
}

if (-not $RemoveAutoLogon.IsPresent) {
    $autoAnswer = Read-Host "Remove Winlogon autologon values if they point to '$GuestAccountName'? [Y/N]"
    if ($autoAnswer -match '^(Y|YES)$') { $RemoveAutoLogon = $true }
}
if ($RemoveAutoLogon) {
    $winlogon = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    $currentDefaultUser = (Get-ItemProperty -Path $winlogon -Name DefaultUserName -ErrorAction SilentlyContinue).DefaultUserName
    if ($currentDefaultUser -eq $GuestAccountName) {
        Set-ItemProperty -Path $winlogon -Name AutoAdminLogon -Value "0" -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path $winlogon -Name DefaultPassword -ErrorAction SilentlyContinue
        Pass "Removed autologon password and disabled AutoAdminLogon."
    } else {
        Info "Autologon DefaultUserName is not '$GuestAccountName'; autologon values were left unchanged."
    }
}

gpupdate.exe /force | Tee-Object -FilePath $LogFile -Append
if ($LASTEXITCODE -eq 0) { Pass "gpupdate /force completed successfully." } else { Fail "gpupdate /force returned $LASTEXITCODE." }

Info "Uninstall log: $LogFile"
if ($script:Failures -gt 0) {
    Fail "Uninstall completed with $script:Failures failure(s)."
    exit 1
}
Pass "Uninstall completed successfully."
exit 0
