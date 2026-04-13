@echo off
chcp 65001 >nul 2>&1
setlocal enabledelayedexpansion

:: ====================================================================
:: Claude Code Max Context Patch - Windows Batch Script
::
:: Patches cli.js to allow CLAUDE_CODE_MAX_CONTEXT_TOKENS to work
:: independently of DISABLE_COMPACT.
::
:: Usage: claude-code-patch.bat [command]
::
:: Commands:
::   patch    - Apply the patch (default)
::   status   - Check current patch status
::   rollback - Restore from latest backup
::   info     - Show backup history and settings
::   list     - List all available backups
::
:: Settings: Must set in ~/.claude/settings.json env section:
::   CLAUDE_CODE_MAX_CONTEXT_TOKENS: "500000"
::   CLAUDE_AUTOCOMPACT_PCT_OVERRIDE: "85"
::
:: Non-interactive: set CLAUDE_PATCH_NONINTERACTIVE=1
:: ====================================================================

set "CLI_JS=%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js"
set "PATCH_DIR=%~dp0"
set "BACKUP_DIR=%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\.patches"
set "NI=%CLAUDE_PATCH_NONINTERACTIVE%"

:: ====================================================================
:: Helper: get_timestamp
:: ====================================================================
:get_timestamp
    for /f "tokens=2 delims==" %%I in ('wmic os get localdatetime /value 2^>nul') do set "dt=%%I"
    set "TS=%dt:~0,8%_%dt:~8,6%"
    goto :eof

:: ====================================================================
:: Helper: wait_for_key (only in interactive mode)
:: ====================================================================
:wait
    if "!NI!" equ "1" goto :eof
    pause
    goto :eof

:: ====================================================================
:: Helper: write_patch_notes
:: ====================================================================
:write_patch_notes
    set "NOTES_FILE=%PATCH_DIR%patch-notes-%TS%.txt"
    (
        echo ================================================================
        echo Claude Code Max Context Patch - %TS%
        echo ================================================================
        echo.
        echo [What] Patch cli.js rv() function to remove DISABLE_COMPACT
        echo        dependency from CLAUDE_CODE_MAX_CONTEXT_TOKENS
        echo.
        echo [Why]  Original code: if(DISABLE_COMPACT && MAX_CONTEXT_TOKENS)
        echo        Patched code:  if(MAX_CONTEXT_TOKENS)
        echo        This allows custom context window without disabling
        echo        auto-compaction.
        echo.
        echo [Settings]
        echo   CLAUDE_CODE_MAX_CONTEXT_TOKENS = %MAX_CONTEXT_VAL%
        echo   CLAUDE_AUTOCOMPACT_PCT_OVERRIDE = %AUTOCOMPACT_VAL%
        echo.
        echo [Backup] %BACKUP_FILE%
        echo [Patched] %CLI_JS%
        echo [File size before] %BEFORE_SIZE% bytes
        echo [File size after] %AFTER_SIZE% bytes
        echo.
        echo [How to rollback manually]
        echo   1. Copy backup over cli.js:
        echo      copy /Y "%BACKUP_FILE%" "%CLI_JS%"
        echo   2. Restart Claude Code
        echo   3. Run /context to verify it shows 200k again
        echo.
        echo [How to re-patch manually]
        echo   1. Open cli.js in a text editor
        echo   2. Search for: F6(process.env.DISABLE_COMPACT)
        echo   3. Remove "F6(process.env.DISABLE_COMPACT)&&" from the condition
        echo   4. Save and restart Claude Code
        echo.
        echo [Known issues]
        echo - Claude Code updates may overwrite this patch
        echo - If /context still shows 200k, re-run this script
        echo - If pattern changes, patch may need updating
        echo.
        echo [Claude Code version]
    ) > "%NOTES_FILE%"

    for /f "tokens=*" %%V in ('node -e "try{console.log(require('%APPDATA:/=\%/npm/node_modules/@anthropic-ai/claude-code/package.json').version)}catch(e){console.log('unknown')}" 2^>nul') do (
        echo %%V >> "%NOTES_FILE%"
    )

    echo. >> "%NOTES_FILE%"
    echo ================================================================ >> "%NOTES_FILE%"
    goto :eof

:: ====================================================================
:: PATCH
:: ====================================================================
:do_patch
    if not exist "%CLI_JS%" (
        echo [ERROR] cli.js not found at:
        echo   %CLI_JS%
        echo.
        echo Make sure Claude Code is installed.
        call :wait
        exit /b 1
    )

    if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

    :: Check if already patched
    findstr /C:"if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS){" "%CLI_JS%" >nul 2>&1
    if !errorlevel! equ 0 (
        findstr /C:"F6(process.env.DISABLE_COMPACT)&&process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS" "%CLI_JS%" >nul 2>&1
        if !errorlevel! neq 0 (
            echo [WARN] Already patched. No action needed.
            echo.
            echo To verify, restart Claude Code and run: /context
            call :wait
            exit /b 0
        )
    )

    :: Check if original pattern exists
    findstr /C:"F6(process.env.DISABLE_COMPACT)&&process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS" "%CLI_JS%" >nul 2>&1
    if !errorlevel! neq 0 (
        echo [ERROR] Original pattern not found!
        echo Claude Code source code may have changed.
        echo.
        echo Run "claude-code-patch.bat status" to check current state.
        call :wait
        exit /b 1
    )

    :: Get timestamp
    call :get_timestamp

    :: Get file size before
    for %%F in ("%CLI_JS%") do set "BEFORE_SIZE=%%~zF"

    :: Read current settings
    set "MAX_CONTEXT_VAL=not set"
    set "AUTOCOMPACT_VAL=not set"
    if exist "%USERPROFILE%\.claude\settings.json" (
        for /f "tokens=*" %%L in ('findstr /C:"CLAUDE_CODE_MAX_CONTEXT_TOKENS" "%USERPROFILE%\.claude\settings.json" 2^>nul') do (
            set "LINE=%%L"
            set "LINE=!LINE:"=!"
            set "LINE=!LINE: =!"
            set "LINE=!LINE:CLAUDE_CODE_MAX_CONTEXT_TOKENS=!"
            set "LINE=!LINE:,=!"
            set "LINE=!LINE:}=!"
            set "MAX_CONTEXT_VAL=!LINE!"
        )
        for /f "tokens=*" %%L in ('findstr /C:"CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" "%USERPROFILE%\.claude\settings.json" 2^>nul') do (
            set "LINE=%%L"
            set "LINE=!LINE:"=!"
            set "LINE=!LINE: =!"
            set "LINE=!LINE:CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=!"
            set "LINE=!LINE:,=!"
            set "LINE=!LINE:}=!"
            set "AUTOCOMPACT_VAL=!LINE!"
        )
    )

    :: Create backup
    set "BACKUP_FILE=%BACKUP_DIR%\cli.js.bak.%TS%"
    echo [INFO] Backing up cli.js
    echo   -> %BACKUP_FILE%
    copy /Y "%CLI_JS%" "%BACKUP_FILE%" >nul

    :: Write patch notes
    call :write_patch_notes

    :: Apply patch using PowerShell
    echo [INFO] Applying patch...
    powershell -NoProfile -Command "$f='%CLI_JS%';$c=[System.IO.File]::ReadAllText($f);if($c -match 'if\(F6\(process\.env\.DISABLE_COMPACT\)\)\&\&process\.env\.CLAUDE_CODE_MAX_CONTEXT_TOKENS'){[System.IO.File]::WriteAllText($f,$c.Replace('if(F6(process.env.DISABLE_COMPACT))&&process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS','if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS)'));exit 0}else{exit 1}"

    if !errorlevel! neq 0 (
        echo [WARN] PowerShell method failed, trying alternate method...
        powershell -NoProfile -Command "(Get-Content '%CLI_JS%' -Raw) -replace 'if\\\(F6\\\(process\\.env\\.DISABLE_COMPACT\\\)\)\\\&\\\&process\\.env\\.CLAUDE_CODE_MAX_CONTEXT_TOKENS', 'if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS)' | Set-Content '%CLI_JS%' -NoNewline"
    )

    :: Verify patch
    findstr /C:"if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS){" "%CLI_JS%" >nul 2>&1
    if !errorlevel! neq 0 (
        echo [ERROR] Patch verification failed!
        echo [INFO] Rolling back...
        copy /Y "%BACKUP_FILE%" "%CLI_JS%" >nul
        echo [OK] Rolled back to backup.
        echo.
        echo See notes: %NOTES_FILE%
        call :wait
        exit /b 1
    )

    :: Get file size after
    for %%F in ("%CLI_JS%") do set "AFTER_SIZE=%%~zF"

    echo [OK] Patch applied successfully!
    echo   Before: %BEFORE_SIZE% bytes
    echo   After:  %AFTER_SIZE% bytes
    echo.
    echo [INFO] Backup:    %BACKUP_FILE%
    echo [INFO] Notes:     %NOTES_FILE%
    echo.
    echo [INFO] Restart Claude Code and run /context to verify.
    echo.

    :: Append sizes to notes file
    if exist "%NOTES_FILE%" (
        powershell -NoProfile -Command "(Get-Content '%NOTES_FILE%') -replace '\[File size before\] .*', '[File size before] %BEFORE_SIZE% bytes' -replace '\[File size after\] .*', '[File size after] %AFTER_SIZE% bytes' | Set-Content '%NOTES_FILE%' -NoNewline"
    )

    call :wait
    goto :eof

:: ====================================================================
:: STATUS
:: ====================================================================
:do_status
    if not exist "%CLI_JS%" (
        echo [ERROR] cli.js not found at: %CLI_JS%
        call :wait
        exit /b 1
    )

    echo ================================================================
    echo Claude Code Max Context Patch Status
    echo ================================================================
    echo.

    :: Check patch status
    findstr /C:"if(process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS){" "%CLI_JS%" >nul 2>&1
    set "IS_PATCHED=!errorlevel!"

    findstr /C:"F6(process.env.DISABLE_COMPACT)&&process.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS" "%CLI_JS%" >nul 2>&1
    set "HAS_ORIGINAL=!errorlevel!"

    if !IS_PATCHED! equ 0 (
        if !HAS_ORIGINAL! neq 0 (
            echo [OK] PATCHED
            echo   CLAUDE_CODE_MAX_CONTEXT_TOKENS works independently
        ) else (
            echo [WARN] PARTIALLY PATCHED
            echo   Both patched and original patterns found
            echo   Run "patch" to clean up
        )
    ) else if !HAS_ORIGINAL! equ 0 (
        echo [WARN] NOT PATCHED
        echo   CLAUDE_CODE_MAX_CONTEXT_TOKENS requires DISABLE_COMPACT
    ) else (
        echo [ERROR] UNKNOWN
        echo   Source code pattern not recognized
        echo   Claude Code may have changed its code
    )

    echo.
    echo ---------------------------------------------------------------
    echo Backups
    echo ---------------------------------------------------------------

    set "HAS_BACKUPS=0"
    if exist "%BACKUP_DIR%" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%BACKUP_DIR%\cli.js.bak.*" 2^>nul') do (
            set "HAS_BACKUPS=1"
            for %%S in ("%BACKUP_DIR%\%%F") do (
                echo   %%F  (%%~zS bytes, %%~tS)
            )
        )
    )
    for /f "tokens=*" %%F in ('dir /b /o-n "%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js.bak.*" 2^>nul') do (
        set "HAS_BACKUPS=1"
        for %%S in ("%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\%%F") do (
            echo   %%F  [old location] (%%~zS bytes, %%~tS)
        )
    )
    if "!HAS_BACKUPS!" equ "0" echo   (none found)

    echo.
    echo ---------------------------------------------------------------
    echo Settings (%USERPROFILE%\.claude\settings.json)
    echo ---------------------------------------------------------------
    if exist "%USERPROFILE%\.claude\settings.json" (
        for /f "tokens=*" %%L in ('findstr /C:"CLAUDE_CODE_MAX_CONTEXT_TOKENS" "%USERPROFILE%\.claude\settings.json" 2^>nul') do echo   %%L
        for /f "tokens=*" %%L in ('findstr /C:"CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" "%USERPROFILE%\.claude\settings.json" 2^>nul') do echo   %%L
    ) else (
        echo   settings.json not found
    )

    echo.
    echo ---------------------------------------------------------------
    echo Patch Notes
    echo ---------------------------------------------------------------
    if exist "%PATCH_DIR%patch-notes-*.txt" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%PATCH_DIR%patch-notes-*.txt" 2^>nul') do echo   %%F
    ) else (
        echo   (none found)
    )
    if exist "%PATCH_DIR%rollback-notes-*.txt" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%PATCH_DIR%rollback-notes-*.txt" 2^>nul') do echo   %%F
    )
    echo.

    call :wait
    goto :eof

:: ====================================================================
:: ROLLBACK
:: ====================================================================
:do_rollback
    if not exist "%CLI_JS%" (
        echo [ERROR] cli.js not found at: %CLI_JS%
        call :wait
        exit /b 1
    )

    set "FOUND_BACKUP=0"
    set "LATEST_BACKUP="

    if exist "%BACKUP_DIR%" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%BACKUP_DIR%\cli.js.bak.*" 2^>nul') do (
            if "!FOUND_BACKUP!" equ "0" (
                set "LATEST_BACKUP=%BACKUP_DIR%\%%F"
                set "FOUND_BACKUP=1"
            )
        )
    )

    if "!FOUND_BACKUP!" equ "0" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js.bak.*" 2^>nul') do (
            if "!FOUND_BACKUP!" equ "0" (
                set "LATEST_BACKUP=%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\%%F"
                set "FOUND_BACKUP=1"
            )
        )
    )

    if "!FOUND_BACKUP!" equ "0" (
        echo [ERROR] No backup found to rollback to!
        echo.
        echo Looked in:
        echo   %BACKUP_DIR%\cli.js.bak.*
        echo   %APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js.bak.*
        echo.
        echo You may need to reinstall Claude Code to restore the original cli.js.
        call :wait
        exit /b 1
    )

    echo [INFO] Rolling back to:
    echo   !LATEST_BACKUP!
    echo.

    :: Create safety backup
    call :get_timestamp
    set "SAFETY_BACKUP=%BACKUP_DIR%\cli.js.pre-rollback.%TS%"
    if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"
    copy /Y "%CLI_JS%" "!SAFETY_BACKUP!" >nul
    echo [INFO] Safety backup: !SAFETY_BACKUP!

    :: Restore
    copy /Y "!LATEST_BACKUP!" "%CLI_JS%" >nul
    echo [OK] Rolled back successfully!
    echo.
    echo [INFO] Restart Claude Code to use the unpatched version.
    echo.

    :: Write rollback notes
    set "RB_NOTES=%PATCH_DIR%rollback-notes-%TS%.txt"
    (
        echo ================================================================
        echo Rollback - %TS%
        echo ================================================================
        echo.
        echo [What] Restored cli.js from backup
        echo [From] !LATEST_BACKUP!
        echo [Safety backup] !SAFETY_BACKUP!
        echo.
        echo [What this means]
        echo   - CLAUDE_CODE_MAX_CONTEXT_TOKENS will no longer work independently
        echo   - Context window will revert to 200K (default for non-Anthropic models)
        echo   - To re-patch, run: claude-code-patch.bat patch
        echo.
        echo ================================================================
    ) > "!RB_NOTES!"
    echo [INFO] Rollback notes: !RB_NOTES!
    echo.

    call :wait
    goto :eof

:: ====================================================================
:: INFO
:: ====================================================================
:do_info
    echo ================================================================
    echo Claude Code Max Context Patch - Info
    echo ================================================================
    echo.
    echo [Purpose]
    echo   Patches Claude Code's cli.js to allow custom context window
    echo   sizes via CLAUDE_CODE_MAX_CONTEXT_TOKENS environment variable.
    echo.
    echo [Problem]
    echo   Original code required both DISABLE_COMPACT and
    echo   CLAUDE_CODE_MAX_CONTEXT_TOKENS to be set, which disables
    echo   auto-compaction. This patch removes that dependency.
    echo.
    echo [Required Settings]
    echo   Add to ~/.claude/settings.json "env" section:
    echo     "CLAUDE_CODE_MAX_CONTEXT_TOKENS": "500000"
    echo     "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": "85"
    echo.
    echo [Files]
    echo   Script:       %~f0
    echo   Patch dir:    %PATCH_DIR%
    echo   Claude Code:  %CLI_JS%
    echo   Backups:      %BACKUP_DIR%\
    echo.
    echo [Commands]
    echo   patch    - Apply the patch
    echo   status   - Check current state
    echo   rollback - Restore from latest backup
    echo   info     - Show this info
    echo   list     - List all backups with details
    echo.
    echo [Troubleshooting]
    echo   - /context still shows 200k: re-run "patch", restart Claude Code
    echo   - "pattern not found": Claude Code updated, check for new patterns
    echo   - Manual fix: search cli.js for "DISABLE_COMPACT" and "MAX_CONTEXT"
    echo.

    call :wait
    goto :eof

:: ====================================================================
:: LIST
:: ====================================================================
:do_list
    echo ================================================================
    echo Available Backups
    echo ================================================================
    echo.

    set "COUNT=0"

    if exist "%BACKUP_DIR%" (
        for /f "tokens=*" %%F in ('dir /b /o-n "%BACKUP_DIR%\cli.js.bak.*" 2^>nul') do (
            set /a COUNT+=1
            for %%S in ("%BACKUP_DIR%\%%F") do (
                echo [!COUNT!] %%F
                echo     Size: %%~zS bytes
                echo     Date: %%~tS
                echo     Path: %%~fS
                echo.
            )
        )
    )

    for /f "tokens=*" %%F in ('dir /b /o-n "%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js.bak.*" 2^>nul') do (
        set /a COUNT+=1
        for %%S in ("%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\%%F") do (
            echo [!COUNT!] %%F [old location]
            echo     Size: %%~zS bytes
            echo     Date: %%~tS
            echo     Path: %%~fS
            echo.
        )
    )

    if !COUNT! equ 0 (
        echo No backups found.
        echo.
    ) else (
        echo Total: !COUNT! backup(s)
        echo.
    )

    :: Show patch notes content
    if exist "%PATCH_DIR%patch-notes-*.txt" (
        echo ================================================================
        echo Patch Notes
        echo ================================================================
        for /f "tokens=*" %%F in ('dir /b /o-n "%PATCH_DIR%patch-notes-*.txt" 2^>nul') do (
            echo.
            echo --- %%F ---
            type "%PATCH_DIR%%%F"
            echo.
        )
    )

    if exist "%PATCH_DIR%rollback-notes-*.txt" (
        echo ================================================================
        echo Rollback Notes
        echo ================================================================
        for /f "tokens=*" %%F in ('dir /b /o-n "%PATCH_DIR%rollback-notes-*.txt" 2^>nul') do (
            echo.
            echo --- %%F ---
            type "%PATCH_DIR%%%F"
            echo.
        )
    )

    call :wait
    goto :eof

:: ====================================================================
:: Main
:: ====================================================================

set "CMD=%~1"
if "!CMD!"=="" set "CMD=patch"

if "!CMD!"=="patch" goto do_patch
if "!CMD!"=="status" goto do_status
if "!CMD!"=="rollback" goto do_rollback
if "!CMD!"=="info" goto do_info
if "!CMD!"=="list" goto do_list

echo Usage: claude-code-patch.bat [patch^|status^|rollback^|info^|list]
echo.
echo Commands:
echo   patch    - Apply the patch (default)
echo   status   - Check current patch status
echo   rollback - Restore from latest backup
echo   info     - Show info and help
echo   list     - List all backups and notes
call :wait
exit /b 0
