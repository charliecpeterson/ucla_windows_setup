# Chat Session Progress

This document summarizes the work completed during the chat session to convert the original Windows 11 guest profile reset procedure into a reusable setup package.

## Starting Point

The user provided a Word document named:

```text
Windows_11_Guest_Profile_Reset_Shutdown_Only_Guide_GG20260430_Updated.docx
```

The document described a validated Windows 11 setup where:

- Restart keeps the guest profile.
- Full shutdown resets the guest profile on the next boot.
- The final design uses one Local Group Policy Startup script.
- No Shutdown script or scheduled task is used.
- `DelProf2.exe` performs the profile deletion.
- Fast Startup and hibernation must be disabled.

The original validated guest account name was `History`.

## First Batch Package

An initial shareable batch package was created with:

- `Install_Guest_Profile_Reset.bat`
- `ResetHistoryProfileStartup.cmd`
- `Remove_Guest_Profile_Reset.bat`
- `README_Guest_Profile_Reset.txt`

The first installer:

- Checked for Administrator rights.
- Created or enabled the `History` account.
- Installed `DelProf2.exe` to `C:\Windows\System32`.
- Installed the startup script to `C:\Temp`.
- Configured Local Group Policy startup script entries.
- Applied timing and power settings.
- Ran `gpupdate /force`.

## Testing and Issues Found

The installer was tested on the current Windows 11 Enterprise machine. During testing, several real issues were found and corrected.

### Issue 1: Missing Local GPO `scripts.ini`

The early installer wrote registry startup script entries but did not also write:

```text
C:\Windows\System32\GroupPolicy\Machine\Scripts\Startup\scripts.ini
```

This was fixed by writing the Local Group Policy startup script file as well as the registry entries.

### Issue 2: Empty Registry Parameters Were Wrong

The command:

```bat
reg add ... /v Parameters /t REG_SZ /d "" /f
```

stored `/f` as the value data in testing.

This was fixed by using:

```bat
reg add ... /v Parameters /t REG_SZ /f
```

which creates a truly empty `Parameters` value.

### Issue 3: Guest Account Creation Failed in Unattended Testing

The initial unattended/elevated test used piped prompt answers. Batch variable expansion inside parenthesized blocks caused the installer to miss the intended `History` answer and skip account creation.

This was fixed by:

- Enabling delayed expansion.
- Adding explicit unattended variables.
- Removing pause behavior for unattended runs.

After the fixes, the installer was rerun elevated.

## Verified Machine State

After the corrected elevated run, the following were verified:

- `History` account exists.
- `History` account is active.
- `History` belongs to the local `Users` group.
- `DelProf2.exe` exists at `C:\Windows\System32\DelProf2.exe`.
- Startup reset script exists at `C:\Temp\ResetHistoryProfileStartup.cmd`.
- Local Group Policy startup `scripts.ini` points to the startup script.
- Startup script registry entries point to the startup script.
- Startup script parameters are blank.
- Startup scripts are configured to run synchronously.
- Group Policy script wait time is 600 seconds.
- Hibernation and Fast Startup are disabled.
- `gpupdate /force` completed successfully.

It was also noted that `C:\Users\History` does not exist until the first time the `History` account logs in. This is normal.

## New Reusable Project

The user then requested a reusable project that can generate setup files for new machines. Requirements included:

- New machine has an admin account named `crc`.
- Prompt for the new guest account name.
- Include verification at each step.
- Write pass/fail logs.
- Test file creation and deletion if possible.
- Optionally make the new machine default to logging into the guest account.

A new project was created:

```text
GuestProfileResetSetupProject
```

## Project Files

The project includes:

```text
Build-GuestProfileResetPackage.ps1
DelProf2.exe
src\
```

The `src` folder includes:

```text
Setup_Guest_Profile_Reset.bat
Verify_Guest_Profile_Reset.bat
Uninstall_Guest_Profile_Reset.bat
Install-GuestProfileReset.ps1
Verify-GuestProfileReset.ps1
Uninstall-GuestProfileReset.ps1
ResetGuestProfileStartup.cmd.template
README_NewMachineSetup.txt
Advanced_Unattended_Examples.txt
```

## New Setup Behavior

The new PowerShell-based installer:

- Requests Administrator elevation from the batch wrapper.
- Verifies Administrator rights.
- Verifies expected admin account `crc` exists and is enabled.
- Prompts for the guest account name.
- Creates or enables the guest account.
- Adds the guest account to local `Users`.
- Creates and deletes a setup test text file.
- Installs `DelProf2.exe`.
- Generates `C:\Temp\ResetGuestProfileStartup.cmd` from a template.
- Writes Local Group Policy `scripts.ini`.
- Writes Local Group Policy startup script registry entries.
- Applies startup timing policy values.
- Disables hibernation and Fast Startup.
- Optionally configures autologon.
- Runs verification.
- Writes logs to `C:\Temp\GuestProfileResetSetup`.

## Verification Behavior

The verifier checks:

- `crc` admin account.
- Guest account existence and enabled state.
- Guest account local `Users` membership.
- `DelProf2.exe` in `System32`.
- Startup script existence and target account.
- Local GPO `scripts.ini`.
- Local GPO registry entries.
- Startup script parameters are blank.
- Required timing policies.
- Hibernation and Fast Startup disabled.
- General setup test file create/delete.
- Guest Desktop file create/delete if the guest profile already exists and is accessible.
- Optional autologon values if expected.

The verifier logs pass/fail results to:

```text
C:\Temp\GuestProfileResetSetup
```

## Autologon Decision

Autologon was made optional because Windows autologon stores the guest password in Winlogon registry values. The setup script prompts before enabling it.

If selected, it writes:

- `AutoAdminLogon`
- `DefaultUserName`
- `DefaultDomainName`
- `DefaultPassword`

under:

```text
HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon
```

## Generated Package

The final generated new-machine package is:

```text
GuestProfileResetSetupProject\dist\GuestProfileResetSetup_NewMachine.zip
```

The project was then extended to produce a single-file executable:

```text
GuestProfileResetSetupProject\dist\GuestProfileResetSetup.exe
```

The EXE is a small .NET bootstrapper with the setup zip embedded inside it. It requests Administrator rights, extracts the package to:

```text
C:\Temp\GuestProfileResetSetupPackage
```

and then runs `Setup_Guest_Profile_Reset.bat`.

It contains:

- `Setup_Guest_Profile_Reset.bat`
- `Verify_Guest_Profile_Reset.bat`
- `Uninstall_Guest_Profile_Reset.bat`
- PowerShell install/verify/uninstall scripts.
- Startup script template.
- README/instructions.
- Advanced unattended examples.
- `DelProf2.exe`.

## Current Status

The project and generated package were created successfully. Parser checks were run on the PowerShell scripts. The generated zip contents were inspected to confirm all expected files were included.

## 2026-05-22 Retest and Fixes

The generated `GuestProfileResetSetup.exe` was rerun on the current Windows 11 machine. Initial retesting found that setup could stop after writing Local GPO entries, and verification showed some registry values were blank or missing. The root cause was the PowerShell registry helper in `Install-GuestProfileReset.ps1`; it checked for the registry key object instead of reliably writing the requested value.

Fixes made:

- `Set-RegValue` now creates the registry key only if it does not exist, then writes the value with `New-ItemProperty -Force`.
- The no-prompt `-NoPause` path now skips the autologon and optional Edge cleanup prompts, defaulting both to not requested.
- When autologon is not selected and the guest account already exists, setup now explicitly sets the guest account to use a blank password.
- The package was rebuilt after these fixes.

Latest elevated no-autologon run for `History` passed setup and verification:

- `History` exists and is enabled.
- `History` is in the local `Users` group.
- Setup logged `Set 'History' to use a blank password.`
- Autologon was not configured.
- `DelProf2.exe` exists in `C:\Windows\System32`.
- Startup script and Local GPO `scripts.ini` are installed.
- Local GPO startup registry entries verify correctly.
- Startup scripts run synchronously.
- Max GPO script wait is 600 seconds.
- Fast Startup and hibernation are disabled.
- `gpupdate /force` completed successfully.
- Verification completed successfully.

Latest logs from the successful run:

```text
C:\Temp\GuestProfileResetSetup\Install_20260522_150727.log
C:\Temp\GuestProfileResetSetup\Verify_20260522_150737.log
```

## 2026-05-22 New-Machine Shutdown Retest

Logs copied back from a different machine showed setup and verification completed successfully, and the startup script ran after both restart and shutdown. The restart was correctly skipped:

```text
Last shutdown type: restart
Last shutdown type was not power off or shutdown. Skipping delete.
```

After full shutdown, the startup script correctly detected `power off` and invoked DelProf2:

```text
Last shutdown type: power off
Shutdown detected. Deleting History profile.
Listing inactive profiles on 'QVDXT-VN3FT-8XM'.
Including only directories matching: History
Profile still exists after DelProf2.
```

Because DelProf2 only deletes inactive profiles and left `C:\Users\History` behind, `ResetGuestProfileStartup.cmd.template` was updated. The startup script now:

- Logs when DelProf2 leaves the profile folder behind.
- Queries `Win32_UserProfile` for the guest profile object.
- Logs profile SID, local path, loaded state, special state, and status.
- Removes the profile through `Remove-CimInstance` when Windows reports it is not loaded and not special.
- Removes a leftover `C:\Users\<guest>` folder only if no profile object remains for that path.
- Leaves the folder in place and logs why if Windows still reports the profile as loaded.

The package was rebuilt after this startup-script fallback change.

## 2026-05-22 Final New-Machine Test

Logs from the next new-machine test showed the expected end-to-end behavior:

- Setup completed successfully for `History`.
- Verification completed successfully.
- Restart was detected as `restart` and the profile was not deleted.
- Full shutdown was detected as `power off`.
- DelProf2 found `C:\Users\History`, deleted it, and the startup log ended with `Profile deleted or was not present.`

The final user-facing README files were simplified for novice users. They now focus on:

- Running `GuestProfileResetSetup.exe`.
- Choosing the guest account name and autologon option.
- Performing the restart test.
- Performing the shutdown test.
- Copying logs from `C:\Temp\GuestProfileResetSetup` and `C:\Temp\ProfileReset.log` if help is needed.

The final real-world validation for any new machine remains:

1. Run setup.
2. Run verification.
3. Log into the guest account and create a restart test file.
4. Restart and confirm the file remains.
5. Create or leave a shutdown test file.
6. Fully shut down and power on.
7. Confirm the file is gone.
8. Run verification again and review logs.
