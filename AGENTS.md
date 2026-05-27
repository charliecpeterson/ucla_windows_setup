# AGENTS.md

Guidance for AI coding agents working in this project.

## Project Overview

This project packages a Windows 11 Enterprise guest-profile reset setup. The intended behavior is:

- A normal restart keeps the guest user's profile.
- A full shutdown deletes/resets the guest profile on the next boot.
- The reset is implemented with one Local Group Policy Startup script.
- No Shutdown script and no Scheduled Task should be added.
- `DelProf2.exe` is used to delete the inactive guest profile.

The maintained project lives in `GuestProfileResetSetupProject/`. Files at the repository root and under `GuestProfileResetSetupProject/dist/` are generated or legacy deliverables unless a user specifically asks to modify them.

## Important Paths

- `GuestProfileResetSetupProject/README.md` - user-facing setup and validation instructions.
- `GuestProfileResetSetupProject/CHAT_SESSION_PROGRESS.md` - detailed history and context from prior work.
- `GuestProfileResetSetupProject/Build-GuestProfileResetPackage.ps1` - rebuilds the zip package and single EXE.
- `GuestProfileResetSetupProject/src/` - source setup, verify, uninstall, and startup-script template files.
- `GuestProfileResetSetupProject/bootstrapper/Program.NetFramework.cs` - source used by the package build for the single EXE.
- `GuestProfileResetSetupProject/bootstrapper/Program.cs` - newer C# reference version; not used by the current build script.
- `GuestProfileResetSetupProject/dist/` - generated package folder, zip, and EXE.
- `bup/`, root `*.bat`, root `*.cmd`, and root `README_Guest_Profile_Reset.txt` - earlier shutdown-only batch package artifacts.

## Build

Run this from `GuestProfileResetSetupProject/`:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build-GuestProfileResetPackage.ps1
```

Expected outputs:

```text
GuestProfileResetSetupProject\dist\GuestProfileResetSetup_NewMachine.zip
GuestProfileResetSetupProject\dist\GuestProfileResetSetup.exe
```

The build uses the Windows built-in .NET Framework C# compiler (`csc.exe`) and does not require the .NET SDK. Keep `Program.NetFramework.cs` compatible with older .NET Framework/C# syntax because it is the source compiled by the build script.

## Validation

For syntax-only checks that do not change the machine, prefer:

```powershell
powershell.exe -NoProfile -Command "$null = [System.Management.Automation.Language.Parser]::ParseFile('.\src\Install-GuestProfileReset.ps1',[ref]$null,[ref]$null)"
powershell.exe -NoProfile -Command "$null = [System.Management.Automation.Language.Parser]::ParseFile('.\src\Verify-GuestProfileReset.ps1',[ref]$null,[ref]$null)"
powershell.exe -NoProfile -Command "$null = [System.Management.Automation.Language.Parser]::ParseFile('.\src\Uninstall-GuestProfileReset.ps1',[ref]$null,[ref]$null)"
```

Full functional validation must be done on a Windows test machine:

1. Run `GuestProfileResetSetup.exe` as Administrator.
2. Enter the guest account name, usually `History` unless testing another account.
3. Let setup and verification finish.
4. Sign into the guest account and create `restart-test.txt` on the Desktop.
5. Restart, sign in again, and confirm the file remains.
6. Create `shutdown-test.txt`, fully shut down, power on, and confirm the file is gone.
7. Review logs in `C:\Temp\GuestProfileResetSetup` and runtime reset logs in `C:\Temp\ProfileReset.log`.

## Safety Notes

Be careful with elevated runs. The setup, verify, uninstall, and generated EXE can interact with real local users, Local Group Policy, registry values, power settings, autologon configuration, and `C:\Windows\System32`.

Do not run these elevated unless the user clearly asks for machine-level testing or installation:

- `GuestProfileResetSetupProject\dist\GuestProfileResetSetup.exe`
- `GuestProfileResetSetupProject\src\Setup_Guest_Profile_Reset.bat`
- `GuestProfileResetSetupProject\src\Install-GuestProfileReset.ps1`
- `GuestProfileResetSetupProject\src\Uninstall-GuestProfileReset.ps1`
- root-level install/remove batch files

Autologon support stores the guest password in Winlogon registry values. Do not enable it casually, and keep user-facing docs clear that it requires supervisor/IT approval.

When autologon is not selected, the installer is expected to use a blank password for the guest account. For existing guest accounts, the no-autologon path should clear the guest password.

The startup reset script should treat DelProf2 as the first deletion attempt, then use the `Win32_UserProfile` cleanup fallback if DelProf2 leaves `C:\Users\<guest>` behind. Keep the fallback conservative: do not manually delete the folder if Windows still reports the profile as loaded.

## Development Guidelines

- Edit source files in `GuestProfileResetSetupProject/src/`, `GuestProfileResetSetupProject/bootstrapper/`, and project docs first.
- Rebuild with `Build-GuestProfileResetPackage.ps1` after changing package contents.
- If packaging behavior changes, update `GuestProfileResetSetupProject/README.md` and, when useful, `CHAT_SESSION_PROGRESS.md`.
- Keep scripts compatible with Windows PowerShell on Windows 11 Enterprise.
- Preserve the startup-script design: one Local GPO Startup script, no Shutdown script, no Scheduled Task.
- Keep default admin-account assumptions aligned with the existing project: expected admin account `crc`, default guest account `History`.
- The `-NoPause` install path is intended for unattended/no-prompt runs and should skip autologon and optional Edge cleanup unless those switches are explicitly supplied.
- Use ASCII text for batch, cmd, PowerShell, and docs unless a file already requires otherwise.
- Treat `DelProf2.exe` as a binary dependency. Do not modify or replace it unless the user provides a new approved copy.
- Avoid editing generated files under `dist/` directly; rebuild them from source.

## Known Generated/Runtime Locations

The installed setup writes or uses these machine paths:

```text
C:\Temp\GuestProfileResetSetup
C:\Temp\GuestProfileResetSetupPackage
C:\Temp\ResetGuestProfileStartup.cmd
C:\Temp\ProfileReset.log
C:\Windows\System32\DelProf2.exe
C:\Windows\System32\GroupPolicy\Machine\Scripts\Startup\scripts.ini
```

These are not normal repository files. Treat them as runtime state on the target Windows machine.
