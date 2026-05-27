param(
    [string]$GuestAccountName,
    [string]$AdminAccountName = "crc",
    [switch]$ExpectedAutoLogon
)

$ErrorActionPreference = "Continue"
$LogRoot = "C:\Temp\GuestProfileResetSetup"
$InstallScript = "C:\Temp\ResetGuestProfileStartup.cmd"
$DelProfSystem = "$env:SystemRoot\System32\DelProf2.exe"
$GpoScriptIni = "$env:SystemRoot\System32\GroupPolicy\Machine\Scripts\Startup\scripts.ini"
$LogFile = Join-Path $LogRoot ("Verify_{0}.log" -f (Get-Date -Format "yyyyMMdd_HHmmss"))
$script:Failures = 0

New-Item -ItemType Directory -Path $LogRoot -Force | Out-Null

function Write-Log {
    param([string]$Level, [string]$Message)
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    $line | Tee-Object -FilePath $LogFile -Append
}

function Pass { param([string]$Message) Write-Log "PASS" $Message }
function Info { param([string]$Message) Write-Log "INFO" $Message }
function Fail { param([string]$Message) $script:Failures++; Write-Log "FAIL" $Message }

function Assert-True {
    param([bool]$Condition, [string]$PassMessage, [string]$FailMessage)
    if ($Condition) { Pass $PassMessage } else { Fail $FailMessage }
}

function Get-RegValue {
    param([string]$Path, [string]$Name)
    try {
        return (Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop).$Name
    } catch {
        return $null
    }
}

if ([string]::IsNullOrWhiteSpace($GuestAccountName)) {
    $entered = Read-Host "Guest account name to verify [History]"
    if ([string]::IsNullOrWhiteSpace($entered)) { $GuestAccountName = "History" } else { $GuestAccountName = $entered.Trim() }
}

Info "Verification started for '$GuestAccountName'."

$adminAccount = Get-LocalUser -Name $AdminAccountName -ErrorAction SilentlyContinue
Assert-True ($null -ne $adminAccount) "Expected admin account '$AdminAccountName' exists." "Expected admin account '$AdminAccountName' does not exist."
if ($adminAccount) {
    Assert-True ($adminAccount.Enabled) "Expected admin account '$AdminAccountName' is enabled." "Expected admin account '$AdminAccountName' is disabled."
}

$user = Get-LocalUser -Name $GuestAccountName -ErrorAction SilentlyContinue
Assert-True ($null -ne $user) "Local user '$GuestAccountName' exists." "Local user '$GuestAccountName' does not exist."
if ($user) {
    Assert-True ($user.Enabled) "Local user '$GuestAccountName' is enabled." "Local user '$GuestAccountName' is disabled."
}

try {
    $usersGroup = Get-LocalGroup -SID "S-1-5-32-545"
    $members = Get-LocalGroupMember -Group $usersGroup.Name -ErrorAction Stop
    $isMember = $members | Where-Object { $_.Name -like "*\$GuestAccountName" -or $_.Name -eq $GuestAccountName }
    Assert-True ($null -ne $isMember) "'$GuestAccountName' is in the local Users group." "'$GuestAccountName' is not in the local Users group."
} catch {
    Fail "Could not verify local Users group membership: $($_.Exception.Message)"
}

Assert-True (Test-Path -LiteralPath $DelProfSystem) "DelProf2.exe exists in System32." "DelProf2.exe is missing from System32."

Assert-True (Test-Path -LiteralPath $InstallScript) "Startup reset script exists." "Startup reset script is missing."
if (Test-Path -LiteralPath $InstallScript) {
    $scriptText = Get-Content -LiteralPath $InstallScript -Raw
    Assert-True ($scriptText -match [regex]::Escape("set `"TARGET_USER=$GuestAccountName`"")) "Startup reset script targets '$GuestAccountName'." "Startup reset script does not target '$GuestAccountName'."
}

Assert-True (Test-Path -LiteralPath $GpoScriptIni) "Local GPO scripts.ini exists." "Local GPO scripts.ini is missing."
if (Test-Path -LiteralPath $GpoScriptIni) {
    $iniText = Get-Content -LiteralPath $GpoScriptIni -Raw
    Assert-True ($iniText -match [regex]::Escape("0CmdLine=$InstallScript")) "scripts.ini points to startup script." "scripts.ini does not point to startup script."
}

$gpoScript = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\Scripts\Startup\0\0"
$gpoStateScript = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Scripts\Startup\0\0"
Assert-True ((Get-RegValue $gpoScript "Script") -eq $InstallScript) "Startup script registry entry is correct." "Startup script registry entry is missing or incorrect."
Assert-True ((Get-RegValue $gpoScript "Parameters") -eq "") "Startup script registry parameters are blank." "Startup script registry parameters are not blank."
Assert-True ((Get-RegValue $gpoStateScript "Script") -eq $InstallScript) "Startup script state registry entry is correct." "Startup script state registry entry is missing or incorrect."

Assert-True ((Get-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\CurrentVersion\Winlogon" "SyncForegroundPolicy") -eq 1) "Always wait for network policy is enabled." "Always wait for network policy is not enabled."
Assert-True ((Get-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "RunStartupScriptSync") -eq 1) "Startup scripts run synchronously policy is enabled." "Startup scripts run synchronously policy is not enabled."
Assert-True ((Get-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "MaxGPOScriptWait") -eq 600) "Max GPO script wait is 600 seconds." "Max GPO script wait is not 600 seconds."
Assert-True ((Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" "HiberbootEnabled") -eq 0) "Fast Startup registry value is disabled." "Fast Startup registry value is not disabled."

$power = powercfg.exe /a 2>&1 | Out-String
Assert-True ($power -match "Hibernation has not been enabled") "Hibernation is disabled." "Hibernation does not appear disabled."

$testFile = Join-Path $LogRoot ("VerifyCreateDelete_{0}.txt" -f $GuestAccountName)
try {
    Set-Content -LiteralPath $testFile -Value "Verification create/delete test at $(Get-Date)." -Encoding ASCII
    Assert-True (Test-Path -LiteralPath $testFile) "Verification test file created." "Verification test file was not created."
    Remove-Item -LiteralPath $testFile -Force
    Assert-True (-not (Test-Path -LiteralPath $testFile)) "Verification test file deleted." "Verification test file was not deleted."
} catch {
    Fail "Verification create/delete file test failed: $($_.Exception.Message)"
}

$profileDesktop = "C:\Users\$GuestAccountName\Desktop"
$profileDesktopExists = $false
try {
    $profileDesktopExists = Test-Path -LiteralPath $profileDesktop -ErrorAction Stop
} catch {
    Info "Could not access $profileDesktop for Desktop file test: $($_.Exception.Message)"
}
if ($profileDesktopExists) {
    $desktopTest = Join-Path $profileDesktop "guest-profile-verify-test.txt"
    try {
        Set-Content -LiteralPath $desktopTest -Value "Guest Desktop verification test at $(Get-Date)." -Encoding ASCII
        Assert-True (Test-Path -LiteralPath $desktopTest) "Guest Desktop test file created." "Guest Desktop test file was not created."
        Remove-Item -LiteralPath $desktopTest -Force
        Assert-True (-not (Test-Path -LiteralPath $desktopTest)) "Guest Desktop test file deleted." "Guest Desktop test file was not deleted."
    } catch {
        Fail "Guest Desktop create/delete test failed: $($_.Exception.Message)"
    }
} else {
    Info "Guest profile folder does not exist yet. This is normal before first logon."
}

if ($ExpectedAutoLogon) {
    $winlogon = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    Assert-True ((Get-RegValue $winlogon "AutoAdminLogon") -eq "1") "Autologon is enabled." "Autologon is not enabled."
    Assert-True ((Get-RegValue $winlogon "DefaultUserName") -eq $GuestAccountName) "Autologon default user is '$GuestAccountName'." "Autologon default user is not '$GuestAccountName'."
    Assert-True ((Get-RegValue $winlogon "DefaultDomainName") -eq $env:COMPUTERNAME) "Autologon default domain is this computer." "Autologon default domain is not this computer."
    Assert-True ($null -ne (Get-RegValue $winlogon "DefaultPassword")) "Autologon default password value exists." "Autologon default password value is missing."
} else {
    Info "Autologon verification was not requested."
}

Info "Verification log: $LogFile"
if ($script:Failures -gt 0) {
    Fail "Verification completed with $script:Failures failure(s)."
    exit 1
}

Pass "Verification completed successfully."
exit 0
