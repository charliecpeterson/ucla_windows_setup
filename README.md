# UCLA Windows Setup

This repository maintains the Windows 11 guest-profile reset setup in
`GuestProfileResetSetupProject/`.

The setup is designed so a normal restart keeps the guest user's profile, while
a full shutdown resets the guest profile on the next boot. The implementation
uses one Local Group Policy Startup script and `DelProf2.exe`; it does not add a
Shutdown script or Scheduled Task.

## Maintained Project

Use these files for current development:

- `GuestProfileResetSetupProject/README.md` - setup, test, and rebuild
  instructions.
- `GuestProfileResetSetupProject/src/` - installer, verifier, uninstaller, and
  startup-script template source files.
- `GuestProfileResetSetupProject/bootstrapper/Program.NetFramework.cs` - source
  used to build the single EXE wrapper.
- `GuestProfileResetSetupProject/Build-GuestProfileResetPackage.ps1` - rebuilds
  the generated zip and EXE package.

Generated package outputs under `GuestProfileResetSetupProject/dist/`, copied
test logs, and old root-level package artifacts are intentionally ignored by
Git.

## Rebuild

From `GuestProfileResetSetupProject/` on Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build-GuestProfileResetPackage.ps1
```

Expected generated outputs:

```text
GuestProfileResetSetupProject\dist\GuestProfileResetSetup_NewMachine.zip
GuestProfileResetSetupProject\dist\GuestProfileResetSetup.exe
```
