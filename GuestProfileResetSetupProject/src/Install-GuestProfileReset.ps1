param(
    [string]$GuestAccountName,
    [string]$AdminAccountName = "crc",
    [switch]$ConfigureAutoLogon,
    [string]$GuestPasswordPlainText,
    [switch]$ApplyEdgeCleanup,
    [switch]$NoPause
)

$ErrorActionPreference = "Stop"
$LogRoot = "C:\Temp\GuestProfileResetSetup"
$InstallScript = "C:\Temp\ResetGuestProfileStartup.cmd"
$ProfileResetLog = "C:\Temp\ProfileReset.log"
$DelProfSystem = "$env:SystemRoot\System32\DelProf2.exe"
$GpoScriptDir = "$env:SystemRoot\System32\GroupPolicy\Machine\Scripts\Startup"
$GpoScriptIni = Join-Path $GpoScriptDir "scripts.ini"
$ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$TemplatePath = Join-Path $ScriptRoot "ResetGuestProfileStartup.cmd.template"
$LogFile = Join-Path $LogRoot ("Install_{0}.log" -f (Get-Date -Format "yyyyMMdd_HHmmss"))
$script:Failures = 0

New-Item -ItemType Directory -Path $LogRoot -Force | Out-Null

function Write-Log {
    param([string]$Level, [string]$Message)
    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Level, $Message
    $line | Tee-Object -FilePath $LogFile -Append
}

function Pass {
    param([string]$Message)
    Write-Log "PASS" $Message
}

function Fail {
    param([string]$Message)
    $script:Failures++
    Write-Log "FAIL" $Message
}

function Info {
    param([string]$Message)
    Write-Log "INFO" $Message
}

function Assert-True {
    param([bool]$Condition, [string]$PassMessage, [string]$FailMessage)
    if ($Condition) { Pass $PassMessage } else { Fail $FailMessage }
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-RegValue {
    param(
        [string]$Path,
        [string]$Name,
        [ValidateSet("String","DWord","QWord")]
        [string]$Type,
        $Value
    )
    if (-not (Test-Path -Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    New-ItemProperty -Path $Path -Name $Name -PropertyType $Type -Value $Value -Force | Out-Null
}

function ConvertTo-PlainText {
    param([Security.SecureString]$SecureString)
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureString)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
    }
}

Info "Guest Profile Reset setup started."

if (-not (Test-IsAdmin)) {
    Fail "This setup must be run as Administrator."
    exit 1
}
Pass "Administrator rights confirmed."

$adminAccount = Get-LocalUser -Name $AdminAccountName -ErrorAction SilentlyContinue
if ($adminAccount -and $adminAccount.Enabled) {
    Pass "Expected admin account '$AdminAccountName' exists and is enabled."
} elseif ($adminAccount) {
    Fail "Expected admin account '$AdminAccountName' exists but is disabled."
} else {
    Fail "Expected admin account '$AdminAccountName' was not found."
}

if ([string]::IsNullOrWhiteSpace($GuestAccountName)) {
    $entered = Read-Host "Guest account name [History]"
    if ([string]::IsNullOrWhiteSpace($entered)) {
        $GuestAccountName = "History"
    } else {
        $GuestAccountName = $entered.Trim()
    }
}

if ($GuestAccountName -match '[\\/:;"\[\]\|=,\+\*\?<>\@]') {
    Fail "Guest account name '$GuestAccountName' contains characters Windows local accounts should not use."
    exit 1
}
Pass "Guest account name selected: $GuestAccountName"

if (-not $ConfigureAutoLogon.IsPresent -and -not $NoPause.IsPresent) {
    $autoAnswer = Read-Host "Make Windows automatically log into '$GuestAccountName' at startup? This stores the password in Winlogon registry values. [Y/N]"
    if ($autoAnswer -match '^(Y|YES)$') {
        $ConfigureAutoLogon = $true
    }
} elseif (-not $ConfigureAutoLogon.IsPresent) {
    Info "Autologon was not requested."
}

if ($ConfigureAutoLogon -and [string]::IsNullOrEmpty($GuestPasswordPlainText)) {
    do {
        $securePassword = Read-Host "Enter password to set/use for '$GuestAccountName' autologon" -AsSecureString
        $GuestPasswordPlainText = ConvertTo-PlainText $securePassword
        if ([string]::IsNullOrEmpty($GuestPasswordPlainText)) {
            Write-Host "Autologon needs a non-empty password for reliable Windows sign-in."
        }
    } while ([string]::IsNullOrEmpty($GuestPasswordPlainText))
}

$existingUser = Get-LocalUser -Name $GuestAccountName -ErrorAction SilentlyContinue
if ($null -eq $existingUser) {
    if ([string]::IsNullOrEmpty($GuestPasswordPlainText)) {
        New-LocalUser -Name $GuestAccountName -NoPassword -AccountNeverExpires -PasswordNeverExpires | Out-Null
        Pass "Created local user '$GuestAccountName' with no password."
    } else {
        $secure = ConvertTo-SecureString $GuestPasswordPlainText -AsPlainText -Force
        New-LocalUser -Name $GuestAccountName -Password $secure -AccountNeverExpires -PasswordNeverExpires | Out-Null
        Pass "Created local user '$GuestAccountName' with the provided password."
    }
} else {
    Pass "Local user '$GuestAccountName' already exists."
    if (-not [string]::IsNullOrEmpty($GuestPasswordPlainText)) {
        $secure = ConvertTo-SecureString $GuestPasswordPlainText -AsPlainText -Force
        Set-LocalUser -Name $GuestAccountName -Password $secure
        Pass "Updated password for '$GuestAccountName'."
    } else {
        & net.exe user $GuestAccountName "" | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Pass "Set '$GuestAccountName' to use a blank password."
        } else {
            Fail "Could not set a blank password for '$GuestAccountName'. net user returned exit code $LASTEXITCODE."
        }
    }
}

Enable-LocalUser -Name $GuestAccountName
Assert-True ((Get-LocalUser -Name $GuestAccountName).Enabled) "Guest account is enabled." "Guest account is not enabled."

$usersGroup = Get-LocalGroup -SID "S-1-5-32-545"
try {
    Add-LocalGroupMember -Group $usersGroup.Name -Member $GuestAccountName -ErrorAction Stop
    Pass "Added '$GuestAccountName' to local Users group."
} catch {
    if ($_.Exception.Message -match 'already.*member') {
        Pass "'$GuestAccountName' is already in local Users group."
    } else {
        throw
    }
}

$testFile = Join-Path $LogRoot ("AccountCreateDeleteTest_{0}.txt" -f $GuestAccountName)
Set-Content -LiteralPath $testFile -Value "Created by setup at $(Get-Date)." -Encoding ASCII
Assert-True (Test-Path -LiteralPath $testFile) "Created setup test file successfully." "Could not create setup test file."
Remove-Item -LiteralPath $testFile -Force
Assert-True (-not (Test-Path -LiteralPath $testFile)) "Deleted setup test file successfully." "Could not delete setup test file."

$profileDesktop = "C:\Users\$GuestAccountName\Desktop"
$profileDesktopExists = $false
try {
    $profileDesktopExists = Test-Path -LiteralPath $profileDesktop -ErrorAction Stop
} catch {
    Info "Could not access $profileDesktop for Desktop file test: $($_.Exception.Message)"
}
if ($profileDesktopExists) {
    $desktopTest = Join-Path $profileDesktop "guest-profile-file-test.txt"
    Set-Content -LiteralPath $desktopTest -Value "Desktop create/delete test from setup." -Encoding ASCII
    Assert-True (Test-Path -LiteralPath $desktopTest) "Created test file on existing guest Desktop." "Could not create test file on guest Desktop."
    Remove-Item -LiteralPath $desktopTest -Force
    Assert-True (-not (Test-Path -LiteralPath $desktopTest)) "Deleted test file from existing guest Desktop." "Could not delete test file from guest Desktop."
} else {
    Info "C:\Users\$GuestAccountName does not exist yet. Desktop file test will be available after first guest logon."
}

$delProfLocal = Join-Path $ScriptRoot "DelProf2.exe"
$delProfCOs = "C:\os\DelProf2.exe"
if (Test-Path -LiteralPath $DelProfSystem) {
    Pass "DelProf2.exe already exists in System32."
} elseif (Test-Path -LiteralPath $delProfLocal) {
    Copy-Item -LiteralPath $delProfLocal -Destination $DelProfSystem -Force
    Pass "Copied DelProf2.exe to System32 from package folder."
} elseif (Test-Path -LiteralPath $delProfCOs) {
    Copy-Item -LiteralPath $delProfCOs -Destination $DelProfSystem -Force
    Pass "Copied DelProf2.exe to System32 from C:\os."
} else {
    Fail "DelProf2.exe was not found beside setup, in C:\os, or in System32."
}
Assert-True (Test-Path -LiteralPath $DelProfSystem) "DelProf2.exe is installed at $DelProfSystem." "DelProf2.exe is missing from $DelProfSystem."

New-Item -ItemType Directory -Path "C:\Temp" -Force | Out-Null
if (-not (Test-Path -LiteralPath $TemplatePath)) {
    Fail "Missing startup script template: $TemplatePath"
    exit 1
}
$startupContent = Get-Content -LiteralPath $TemplatePath -Raw
$startupContent = $startupContent.Replace("__GUEST_ACCOUNT__", $GuestAccountName)
Set-Content -LiteralPath $InstallScript -Value $startupContent -Encoding ASCII
Assert-True (Test-Path -LiteralPath $InstallScript) "Startup script installed at $InstallScript." "Startup script was not installed."
Assert-True ((Get-Content -LiteralPath $InstallScript -Raw) -match [regex]::Escape("set `"TARGET_USER=$GuestAccountName`"")) "Startup script targets '$GuestAccountName'." "Startup script does not target '$GuestAccountName'."

New-Item -ItemType Directory -Path $GpoScriptDir -Force | Out-Null
$ini = "[Startup]`r`n0CmdLine=$InstallScript`r`n0Parameters=`r`n"
Set-Content -LiteralPath $GpoScriptIni -Value $ini -Encoding Unicode
Assert-True (Test-Path -LiteralPath $GpoScriptIni) "Local GPO scripts.ini written." "Local GPO scripts.ini was not written."

$gpoBase = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\Scripts\Startup\0"
$gpoScript = Join-Path $gpoBase "0"
$gpoStateBase = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\State\Machine\Scripts\Startup\0"
$gpoStateScript = Join-Path $gpoStateBase "0"

foreach ($base in @($gpoBase, $gpoStateBase)) {
    Set-RegValue $base "DisplayName" "String" "Local Group Policy"
    Set-RegValue $base "FileSysPath" "String" "$env:SystemRoot\System32\GroupPolicy\Machine"
    Set-RegValue $base "GPO-ID" "String" "LocalGPO"
    Set-RegValue $base "GPOName" "String" "Local Group Policy"
    Set-RegValue $base "PSScriptOrder" "DWord" 1
    Set-RegValue $base "SOM-ID" "String" "Local"
}

foreach ($scriptKey in @($gpoScript, $gpoStateScript)) {
    Set-RegValue $scriptKey "Script" "String" $InstallScript
    Set-RegValue $scriptKey "Parameters" "String" ""
    Set-RegValue $scriptKey "IsPowershell" "DWord" 0
    Set-RegValue $scriptKey "ExecTime" "QWord" 0
}
Pass "Local Group Policy startup script registry entries written."

Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\CurrentVersion\Winlogon" "SyncForegroundPolicy" "DWord" 1
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "RunStartupScriptSync" "DWord" 1
Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "RunStartupScriptSync" "DWord" 1
Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" "MaxGPOScriptWait" "DWord" 600
Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" "HiberbootEnabled" "DWord" 0
powercfg.exe /hibernate off | Out-Null
Pass "Startup timing policies and power settings applied."

if (-not $ApplyEdgeCleanup.IsPresent -and -not $NoPause.IsPresent) {
    $edgeAnswer = Read-Host "Apply optional Edge startup/background cleanup policies? [Y/N]"
    if ($edgeAnswer -match '^(Y|YES)$') {
        $ApplyEdgeCleanup = $true
    }
} elseif (-not $ApplyEdgeCleanup.IsPresent) {
    Info "Optional Edge cleanup policies were not requested."
}
if ($ApplyEdgeCleanup) {
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "StartupBoostEnabled" "DWord" 0
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "BackgroundModeEnabled" "DWord" 0
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Edge" "HideFirstRunExperience" "DWord" 1
    Pass "Optional Edge cleanup policies applied."
}

if ($ConfigureAutoLogon) {
    $winlogon = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    Set-RegValue $winlogon "AutoAdminLogon" "String" "1"
    Set-RegValue $winlogon "DefaultUserName" "String" $GuestAccountName
    Set-RegValue $winlogon "DefaultDomainName" "String" $env:COMPUTERNAME
    Set-RegValue $winlogon "DefaultPassword" "String" $GuestPasswordPlainText
    Pass "Autologon configured for '$GuestAccountName'."
} else {
    Info "Autologon was not configured."
}

gpupdate.exe /force | Tee-Object -FilePath $LogFile -Append
if ($LASTEXITCODE -eq 0) {
    Pass "gpupdate /force completed successfully."
} else {
    Fail "gpupdate /force returned exit code $LASTEXITCODE."
}

$verify = Join-Path $ScriptRoot "Verify-GuestProfileReset.ps1"
if (Test-Path -LiteralPath $verify) {
    Info "Running verification script."
    if ($ConfigureAutoLogon) {
        & $verify -GuestAccountName $GuestAccountName -ExpectedAutoLogon
    } else {
        & $verify -GuestAccountName $GuestAccountName
    }
    if ($LASTEXITCODE -eq 0) {
        Pass "Verification script completed successfully."
    } else {
        Fail "Verification script reported failures."
    }
}

Info "Install log: $LogFile"
Info "Startup reset log after boots: $ProfileResetLog"

if ($script:Failures -gt 0) {
    Fail "Setup completed with $script:Failures failure(s)."
    exit 1
}

Pass "Setup completed successfully for '$GuestAccountName'."
exit 0
