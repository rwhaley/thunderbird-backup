@echo off
setlocal
title Thunderbird Email Backup

rem ====================================================================
rem  THUNDERBIRD EMAIL BACKUP
rem  Double-click to copy all Thunderbird email, contacts and settings
rem  to the external backup drive.
rem
rem  ONE-TIME SETUP, done by whoever sets this up:
rem   1. Copy THUNDERBIRD-BACKUP-DRIVE.txt to the top level of the
rem      external drive, for example E:\THUNDERBIRD-BACKUP-DRIVE.txt
rem      That is how this script recognises the right drive, even if
rem      Windows gives it a different letter next time.
rem   2. On each computer, save this file somewhere permanent, such as
rem      Documents. Right-click it, choose Properties, and tick
rem      Unblock if shown.
rem   3. Right-click it again, choose Show more options, then Send to,
rem      then Desktop (create shortcut). Rename the shortcut to
rem      something friendly like "Back up my email".
rem   4. Optional: change MACHINE_NAME, KEEP or HELP_TEXT below.
rem
rem  Each computer and Windows user gets its own folder on the drive,
rem  named "computer name - user name", for example
rem    E:\Thunderbird Backup\KITCHEN-PC - john\2026-12-09 14-30\Thunderbird
rem    E:\Thunderbird Backup\LAPTOP - mary\2026-12-08 19-05\Thunderbird
rem
rem  Each time it runs it:
rem   - refuses to start if another backup window is already open
rem   - checks the MACHINE_NAME setting, the Thunderbird folder and
rem     the backup drive
rem   - if Thunderbird is open, asks the user to press a key and then
rem     closes it normally, since open mail files can't be copied
rem     reliably
rem   - checks the drive has enough free space for another full copy
rem   - copies into a folder named like "2026-12-09 14-30 INCOMPLETE"
rem     and removes the word INCOMPLETE only once every file has been
rem     copied. A backup that is interrupted for any reason, such as
rem     the window being closed, the drive unplugged or a power cut,
rem     is therefore always labelled INCOMPLETE.
rem   - only after a successful backup, deletes the oldest backups in
rem     this computer and user's folder so that just the newest KEEP
rem     remain, and deletes that folder's INCOMPLETE ones
rem   - ends with a big green ALL DONE or red PROBLEM message
rem
rem  Safety rules for deleting:
rem   - Nothing is ever deleted from the computer itself.
rem   - Nothing is deleted unless the new backup succeeded.
rem   - Only this computer and user's own folder on the drive is
rem     looked at.
rem   - Only folders named exactly like 2026-12-09 14-30, or the same
rem     followed by INCOMPLETE, are ever deleted.
rem   - A finished backup is only deleted if it contains the
rem     backup-log.txt this script writes, and never the one just made.
rem   - If the PC's clock looks wrong, nothing is deleted that time.
rem   - With KEEP set to 0, nothing is ever deleted.
rem ====================================================================

rem ---- Settings -------------------------------------------------------
rem Folder to back up. The whole Thunderbird folder (every profile plus
rem profiles.ini) makes restoring simplest. You can also point this at
rem a single profile folder if you prefer. Mail that an account keeps
rem somewhere else, set in its Local Directory setting in Thunderbird,
rem is not included.
set "SOURCE=%APPDATA%\Thunderbird"

rem Marker file that identifies the backup drive.
set "MARKER=THUNDERBIRD-BACKUP-DRIVE.txt"

rem Folder on the backup drive that holds every computer's backups.
set "BACKUP_FOLDER=Thunderbird Backup"

rem The computer part of the folder name. The Windows user name is
rem added automatically, giving for example "KITCHEN-PC - john".
rem The default is the PC's name, read automatically from Windows, so
rem the same script works unchanged on every computer. To use a
rem friendlier name instead, replace the part after the = sign, for
rem example:   set "MACHINE_NAME=Kitchen PC"
rem Use only letters, numbers, spaces and hyphens, and give each
rem computer a different name.
set "MACHINE_NAME=%COMPUTERNAME%"

rem How many backups to keep for this computer and user. After each
rem successful backup, older ones beyond this number are deleted.
rem Set to 0 to keep every backup and never delete anything.
set "KEEP=5"

rem Shown at the bottom of any error message. Avoid the and-sign.
set "HELP_TEXT=If this keeps happening, ask for help."
rem ---------------------------------------------------------------------

rem ---- Internal values: nothing below here needs changing -------------
if not defined MACHINE_NAME set "MACHINE_NAME=%COMPUTERNAME%"
if not defined MACHINE_NAME set "MACHINE_NAME=This Computer"

rem The user part of the folder name. The and-sign and caret are
rem removed because they upset batch scripts; Windows user names can't
rem contain any of the characters that are banned in folder names.
set "USER_PART=x%USERNAME%"
set "USER_PART=%USER_PART:&=%"
set "USER_PART=%USER_PART:^=%"
set "USER_PART=%USER_PART:~1%"
if not defined USER_PART set "USER_PART=user"

set "FOLDER_NAME=%MACHINE_NAME% - %USER_PART%"

rem Backup folder names look like 2026-12-09 14-30. Only folders that
rem match this exactly, or match it followed by INCOMPLETE, are counted
rem or deleted.
set "PATTERN=[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]-[0-9][0-9]"

rem KEEP must be a plain whole number such as 5. Anything else, such as
rem a blank, the word five or 05, becomes 0, which keeps everything.
echo %KEEP%| findstr /R /X /C:"[1-9][0-9]*" >nul || set "KEEP=0"
set /a "KEEP=KEEP"

rem Only one backup may run at a time, even if the shortcut is
rem double-clicked twice. The lock is released automatically when the
rem window closes, however it closes, so it can never get stuck.
set "LOCK=%TEMP%\Thunderbird-Backup.lock"
2>nul (
    9>"%LOCK%" (
        call :main
        (call )
    )
) || goto :already_running
exit /b 0

:already_running
color 4F
echo.
echo  ==================================================
echo.
echo     A BACKUP IS ALREADY RUNNING
echo.
echo  ==================================================
echo.
echo  Another backup window is already open.
echo  Please let that one finish.
echo.
echo  Press any key to close this window.
pause >nul
exit /b 1


rem ====================================================================
:main
set "ERRMSG="
set "ERRHINT="
set "WARN="

echo.
echo  ==================================================
echo     THUNDERBIRD EMAIL BACKUP
echo  ==================================================
echo.
echo  Backing up: %FOLDER_NAME%

rem ---- 1. Check MACHINE_NAME can't point outside its own folder ---------
rem Rejects names containing \ / or : and names made only of dots and
rem spaces. The x in front means the value being checked is never empty.
set "CHECK=x%MACHINE_NAME%"
set "CHECK=%CHECK:\=%"
set "CHECK=%CHECK:/=%"
set "CHECK=%CHECK::=%"
if not "%CHECK%"=="x%MACHINE_NAME%" goto :bad_name
set "CHECK=%CHECK:.=%"
set "CHECK=%CHECK: =%"
if "%CHECK%"=="x" goto :bad_name

rem ---- 2. Make sure the Thunderbird folder is really there -------------
rem profiles.ini is in the whole Thunderbird folder; prefs.js is in a
rem single profile folder.
if exist "%SOURCE%\profiles.ini" goto :source_ok
if exist "%SOURCE%\prefs.js" goto :source_ok
set "ERRMSG=Could not find Thunderbird's email folder on this computer."
set "ERRHINT=Nothing was copied, and the backup drive has not been touched."
goto :fail
:source_ok

rem ---- 3. Find the backup drive by its marker file ---------------------
rem Drive letters D to Z are checked; C is skipped because it is the
rem computer's own drive. If more than one drive has the marker file,
rem the first one found is used.
set "DRIVE="
for %%D in (D E F G H I J K L M N O P Q R S T U V W X Y Z) do (
    if not defined DRIVE if exist "%%D:\%MARKER%" set "DRIVE=%%D:"
)
if defined DRIVE goto :drive_ok
set "ERRMSG=The backup drive was not found."
set "ERRHINT=Plug it in, wait about 10 seconds, then try again."
goto :fail
:drive_ok

set "BACKUP_ROOT=%DRIVE%\%BACKUP_FOLDER%"
set "MACHINE_ROOT=%BACKUP_ROOT%\%FOLDER_NAME%"
set "STAMP=%MACHINE_ROOT%\LAST-BACKUP.txt"

echo  Backup drive found: %DRIVE%
if exist "%STAMP%" type "%STAMP%"
echo.

rem ---- 4. Make sure this computer and user's folder exists -------------
if not exist "%MACHINE_ROOT%\" mkdir "%MACHINE_ROOT%" 2>nul
if exist "%MACHINE_ROOT%\" goto :root_ok
set "ERRMSG=Could not create this computer's folder on the backup drive."
set "ERRHINT=The drive may be full or write-protected."
goto :fail
:root_ok

rem ---- 5. Make sure Thunderbird is closed -------------------------------
rem Only this Windows account's Thunderbird matters, so other people
rem signed in to the same PC are ignored.
:check_tb
tasklist /FI "IMAGENAME eq thunderbird.exe" /FI "USERNAME eq %USERNAME%" 2>nul | find /I "thunderbird.exe" >nul
if errorlevel 1 goto :tb_closed

echo  Thunderbird is open. It needs to be closed for the backup.
echo  If you are writing an email, finish or save it first.
echo.
echo  Press any key and Thunderbird will be closed for you.
pause >nul
rem No /F, so Thunderbird is asked to close normally, not forced.
taskkill /FI "USERNAME eq %USERNAME%" /IM thunderbird.exe >nul 2>&1

rem Wait up to 30 seconds for it to close, then ask the user to close
rem it by hand, and check again.
set /a WAITED=0
:wait_tb
timeout /t 2 /nobreak >nul
tasklist /FI "IMAGENAME eq thunderbird.exe" /FI "USERNAME eq %USERNAME%" 2>nul | find /I "thunderbird.exe" >nul
if errorlevel 1 goto :tb_closed
set /a WAITED+=2
if %WAITED% LSS 30 goto :wait_tb

echo.
echo  Thunderbird is still open. Please close it yourself.
echo  Check for a "Save message?" box. If you only see its icon
echo  near the clock, right-click the icon and choose Exit.
echo.
echo  Then press any key to carry on.
pause >nul
goto :check_tb

:tb_closed
rem Give Thunderbird a moment to finish writing its files.
timeout /t 3 /nobreak >nul

rem ---- 6. Name this backup with the date and time -----------------------
rem The invariant culture gives the same format on every PC, whatever
rem its regional settings, so the folders sort oldest to newest.
:make_name
set "BACKUP_NAME="
for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString('yyyy-MM-dd HH-mm', [Globalization.CultureInfo]::InvariantCulture)"') do set "BACKUP_NAME=%%T"
if not defined BACKUP_NAME goto :bad_date
echo %BACKUP_NAME%| findstr /R /X /C:"%PATTERN%" >nul
if errorlevel 1 goto :bad_date

set "FINAL_DIR=%MACHINE_ROOT%\%BACKUP_NAME%"
set "WORK_NAME=%BACKUP_NAME% INCOMPLETE"
set "WORK_DIR=%MACHINE_ROOT%\%WORK_NAME%"
set "LOG=%WORK_DIR%\backup-log.txt"

rem If a backup was already made or attempted this minute, wait for the
rem next minute so this one gets its own folder rather than mixing.
if exist "%FINAL_DIR%\" goto :name_taken
if exist "%WORK_DIR%\" goto :name_taken
goto :name_free
:name_taken
echo  Waiting a moment so this backup gets its own folder name...
timeout /t 20 /nobreak >nul
goto :make_name
:name_free

rem ---- 7. Check there is room for this copy -----------------------------
rem Measures the Thunderbird folder and checks the drive has that much
rem free space, plus 5 percent to spare. Because old backups are only
rem removed after the new one has succeeded, a drive that is kept full
rem needs room for one more copy than KEEP. If the size can't be
rem measured, the backup goes ahead and any shortage is reported when
rem the copy fails.
echo  Checking there is enough space on the backup drive...
set "SPACE=OK"
for /f "delims=" %%A in ('powershell -NoProfile -Command "try { $s = 0; foreach ($f in [IO.Directory]::EnumerateFiles($env:SOURCE, '*', 'AllDirectories')) { $s += (New-Object IO.FileInfo $f).Length }; $free = (New-Object IO.DriveInfo $env:DRIVE).AvailableFreeSpace; if ($free -gt $s * 1.05) { 'OK' } else { 'This backup needs about {0:N1} GB but the drive only has {1:N1} GB free.' -f ($s / 1GB), ($free / 1GB) } } catch { 'OK' }"') do set "SPACE=%%A"
if "%SPACE%"=="OK" goto :space_ok
set "ERRMSG=%SPACE%"
set "ERRHINT=Nothing was copied. Delete some of the oldest dated folders inside %BACKUP_ROOT%."
goto :fail
:space_ok
echo.

rem ---- 8. Copy into the INCOMPLETE folder ------------------------------
mkdir "%WORK_DIR%" 2>nul
if exist "%WORK_DIR%\" goto :work_ok
set "ERRMSG=Could not create the backup folder on the drive."
set "ERRHINT=The drive may be full or write-protected."
goto :fail
:work_ok

echo  Backing up to: %BACKUP_FOLDER%\%FOLDER_NAME%\%BACKUP_NAME%
echo  Please don't unplug the drive. This can take a while.
echo  A list of files will scroll past. That is normal.
echo.

rem Copies only, from the computer to the drive. Robocopy is not given
rem any option that deletes files, so it never removes anything.
rem /E    copy every file and folder, including empty folders
rem /XJ   skip junction points
rem /R:2 /W:5  retry a failed file twice, 5 seconds apart
rem /NP /NDL /NJH /NJS  show only the names of the files copied
rem /LOG /TEE  save that list to backup-log.txt and show it on screen
robocopy "%SOURCE%" "%WORK_DIR%\Thunderbird" /E /XJ /R:2 /W:5 /NP /NDL /NJH /NJS /LOG:"%LOG%" /TEE
set "RC=%ERRORLEVEL%"

rem Robocopy codes 0 to 7 mean success; 8 or more means something failed.
if %RC% GEQ 8 goto :copy_failed

rem ---- 9. Mark the backup as finished -----------------------------------
rem Removes INCOMPLETE from the folder name. Tries up to 5 times,
rem because antivirus or Windows Search can briefly hold files open
rem just after they are written.
set /a TRIES=0
:rename_work
ren "%WORK_DIR%" "%BACKUP_NAME%" 2>nul
if exist "%FINAL_DIR%\" goto :renamed
set /a TRIES+=1
if %TRIES% GEQ 5 goto :rename_failed
timeout /t 3 /nobreak >nul
goto :rename_work
:renamed

rem Shown at the start of the next run.
> "%STAMP%" echo  Last successful backup: %DATE% at %TIME:~0,5%  (folder %BACKUP_NAME%)

rem ---- 10. Remove this computer and user's old backups -------------------
set /a REMOVED=0

rem The backup just made should be the newest. If it isn't, the PC's
rem clock is probably wrong, so the dates can't be trusted and nothing
rem is deleted this time.
set "NEWEST="
for /f "delims=" %%B in ('dir /b /ad /o-n "%MACHINE_ROOT%" 2^>nul ^| findstr /R /X /C:"%PATTERN%"') do if not defined NEWEST set "NEWEST=%%B"
if /I "%NEWEST%"=="%BACKUP_NAME%" goto :clock_ok
set "WARN=This computer's date or time may be wrong, so no old backups were removed."
goto :prune_done
:clock_ok

if %KEEP% LSS 1 goto :prune_done

echo.
echo  Tidying up old backups...
rem Finished backups, newest first. The first KEEP are skipped, so they
rem are kept; each one after that goes to :remove_old for more checks.
for /f "skip=%KEEP% delims=" %%B in ('dir /b /ad /o-n "%MACHINE_ROOT%" 2^>nul ^| findstr /R /X /C:"%PATTERN%"') do call :remove_old "%%B"

rem Folders still marked INCOMPLETE are attempts that never finished, or
rem old backups that :remove_old could not fully delete. Neither is of
rem any use now there is a newer good backup.
for /f "delims=" %%B in ('dir /b /ad "%MACHINE_ROOT%" 2^>nul ^| findstr /R /X /C:"%PATTERN% INCOMPLETE"') do call :remove_incomplete "%%B"
:prune_done

rem Counts finished backups only, not INCOMPLETE ones.
set "COUNT=0"
for /f %%N in ('dir /b /ad "%MACHINE_ROOT%" 2^>nul ^| findstr /R /X /C:"%PATTERN%" ^| find /c /v ""') do set "COUNT=%%N"

cls
color 2F
echo.
echo  ==================================================
echo.
echo     ALL DONE - YOUR EMAIL IS BACKED UP
echo.
echo  ==================================================
echo.
echo  Saved in: %BACKUP_FOLDER%\%FOLDER_NAME%\%BACKUP_NAME%
echo  Backups in this folder: %COUNT%
if %REMOVED% GTR 0 echo  Older backups removed: %REMOVED%
if defined WARN echo.
if defined WARN echo  NOTE: %WARN%
echo.
echo  You can open Thunderbird again and unplug the drive.
echo.
echo  Press any key to close this window.
pause >nul
exit /b 0


rem ---- Problems ------------------------------------------------------------
:bad_name
set "ERRMSG=The MACHINE_NAME setting in this script can't be used as a folder name."
set "ERRHINT=Nothing was copied. Use only letters, numbers, spaces and hyphens."
goto :fail

:bad_date
set "ERRMSG=Could not read today's date to name the backup folder."
set "ERRHINT=Nothing was copied."
goto :fail

:copy_failed
set "ERRMSG=Some files could not be copied. The drive may be full or unplugged."
set "ERRHINT=This attempt is labelled INCOMPLETE and will be removed after the next successful backup. Earlier backups are fine."
goto :fail

:rename_failed
set "ERRMSG=The files were copied, but the backup could not be marked as finished."
set "ERRHINT=Please try again in a minute. Earlier backups are fine."
goto :fail

:fail
color 4F
echo.
echo  ==================================================
echo.
echo     PROBLEM - THE BACKUP DID NOT FINISH
echo.
echo  ==================================================
echo.
echo  %ERRMSG%
if defined ERRHINT echo  %ERRHINT%
echo.
echo  %HELP_TEXT%
echo.
echo  Press any key to close this window.
pause >nul
exit /b 1


rem ---- Deleting, with extra checks -----------------------------------------
:remove_old
rem The folder name passed in has already matched PATTERN exactly.
if "%~1"=="" goto :eof
rem Never the backup just made.
if /I "%~1"=="%BACKUP_NAME%" goto :eof
rem Only folders this script created, which always contain its log.
if not exist "%MACHINE_ROOT%\%~1\backup-log.txt" goto :eof
rem Never if relabelling it would clash with a folder already there.
if exist "%MACHINE_ROOT%\%~1 INCOMPLETE\" goto :eof
echo  Removing old backup: %~1
rem Relabel first, so that if deleting stops part-way the leftover is
rem clearly marked INCOMPLETE rather than looking like a good backup.
ren "%MACHINE_ROOT%\%~1" "%~1 INCOMPLETE" 2>nul
if not exist "%MACHINE_ROOT%\%~1 INCOMPLETE\" goto :eof
rd /s /q "%MACHINE_ROOT%\%~1 INCOMPLETE" 2>nul
if not exist "%MACHINE_ROOT%\%~1 INCOMPLETE\" set /a REMOVED+=1
goto :eof

:remove_incomplete
rem The folder name passed in has already matched PATTERN plus INCOMPLETE.
if "%~1"=="" goto :eof
rem Never this run's own folder. It has already been renamed by now, so
rem this is only a safety net.
if /I "%~1"=="%WORK_NAME%" goto :eof
echo  Removing unfinished backup: %~1
rd /s /q "%MACHINE_ROOT%\%~1" 2>nul
goto :eof
