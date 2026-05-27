Guest Profile Reset Setup

This tool sets up a Windows 11 computer so the History guest profile resets after a full shutdown. A normal restart keeps the guest profile.

Use the EXE
1. Copy GuestProfileResetSetup.exe to the computer.
2. Double-click GuestProfileResetSetup.exe.
3. Approve the Windows security/UAC prompt.
4. When asked for the guest account name, press Enter to use History, or type the correct guest name.
5. When asked about autologon, choose the option your supervisor or IT team wants.
6. Wait until setup says it finished.

If you do not use autologon, the guest account can use a blank password.

Test it

Restart test
1. Sign into the guest account.
2. Create a Desktop file named restart-test.txt.
3. Restart the computer.
4. Sign back into the guest account.
5. Confirm restart-test.txt is still there.

Expected result: the file stays.

Shutdown test
1. Sign into the guest account.
2. Create a Desktop file named shutdown-test.txt.
3. Fully shut down the computer.
4. Power the computer back on.
5. Sign back into the guest account.
6. Confirm shutdown-test.txt is gone.

Expected result: the file is gone.

Logs
Setup and verification logs:
C:\Temp\GuestProfileResetSetup

Restart/shutdown reset log:
C:\Temp\ProfileReset.log

If the shutdown test does not work, copy both log locations for review.

Notes
- The setup disables Fast Startup and hibernation so shutdown detection works correctly.
- Autologon stores the guest password in Windows registry values. Use autologon only if approved by your supervisor or IT policy.
- The setup was tested successfully: restart kept the guest profile, and full shutdown reset the guest profile.

Zip option
If you received GuestProfileResetSetup_NewMachine.zip instead of the EXE:
1. Extract the zip.
2. Double-click Setup_Guest_Profile_Reset.bat.
3. Follow the same prompts.
