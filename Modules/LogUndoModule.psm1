function Initialize-RenameLog {
    <#
    .SYNOPSIS
        Creates a new rename session log entry structure.
    #>
    [CmdletBinding()]
    param(
        [string]$LogFile = "rename_log.json"
    )

    return @{
        LogFile   = $LogFile
        Timestamp = (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')
        Entries   = [System.Collections.ArrayList]::new()
    }
}

function Add-RenameLogEntry {
    <#
    .SYNOPSIS
        Adds a single rename operation to the session log.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Log,
        [Parameter(Mandatory)][string]$OldPath,
        [Parameter(Mandatory)][string]$NewPath
    )

    [void]$Log.Entries.Add(@{
        OldPath = $OldPath
        NewPath = $NewPath
    })
}

function Save-RenameLog {
    <#
    .SYNOPSIS
        Appends the current session log to the log file (JSON array of sessions).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Log
    )

    if ($Log.Entries.Count -eq 0) { return }

    $session = @{
        Timestamp = $Log.Timestamp
        Entries   = @($Log.Entries)
    }

    $existing = @()
    if (Test-Path $Log.LogFile) {
        try {
            $content = Get-Content -Path $Log.LogFile -Raw -ErrorAction Stop
            $existing = @(ConvertFrom-Json $content -ErrorAction Stop)
        }
        catch {
            Write-Warning "Could not read existing log. Starting fresh."
            $existing = @()
        }
    }

    # ConvertFrom-Json may return a single object instead of array
    if ($existing -isnot [array]) { $existing = @($existing) }

    $all = @($existing) + @($session)
    $json = ConvertTo-Json -InputObject $all -Depth 10
    Set-Content -Path $Log.LogFile -Value $json -Encoding UTF8
    Write-Host "Log saved to $($Log.LogFile) ($($Log.Entries.Count) renames in this session)." -ForegroundColor Green
}

function Invoke-UndoRename {
    <#
    .SYNOPSIS
        Undoes the most recent rename session from the log file.
    #>
    [CmdletBinding()]
    param(
        [string]$LogFile = "rename_log.json",
        [switch]$DryRun
    )

    if (-not (Test-Path $LogFile)) {
        Write-Warning "Log file not found: $LogFile"
        return
    }

    $content = Get-Content -Path $LogFile -Raw
    $sessions = @(ConvertFrom-Json $content)
    if ($sessions -isnot [array]) { $sessions = @($sessions) }

    if ($sessions.Count -eq 0) {
        Write-Warning "No sessions found in log."
        return
    }

    $lastSession = $sessions[-1]
    Write-Host "Undoing session from $($lastSession.Timestamp) ($($lastSession.Entries.Count) files)..." -ForegroundColor Cyan

    $undone = 0
    # Reverse order to avoid conflicts
    $entries = @($lastSession.Entries)
    [array]::Reverse($entries)

    foreach ($entry in $entries) {
        $oldPath = $entry.OldPath
        $newPath = $entry.NewPath

        if (-not (Test-Path -LiteralPath $newPath)) {
            Write-Warning "  Cannot undo: '$newPath' not found (may have been moved/deleted)."
            continue
        }
        if ((Test-Path -LiteralPath $oldPath) -and ($oldPath -ne $newPath)) {
            Write-Warning "  Cannot undo: '$oldPath' already exists. Skipping to avoid overwrite."
            continue
        }

        if ($DryRun) {
            Write-Host "  [DryRun] Would rename: $(Split-Path $newPath -Leaf)" -ForegroundColor Yellow
            Write-Host "                     -> $(Split-Path $oldPath -Leaf)" -ForegroundColor Yellow
        }
        else {
            Rename-Item -LiteralPath $newPath -NewName (Split-Path $oldPath -Leaf)
            Write-Host "  Restored: $(Split-Path $oldPath -Leaf)" -ForegroundColor Green
        }
        $undone++
    }

    if (-not $DryRun -and $undone -gt 0) {
        # Remove last session from log
        if ($sessions.Count -le 1) {
            Remove-Item -Path $LogFile -Force
            Write-Host "Log file cleared (was the only session)."
        }
        else {
            $remaining = @($sessions[0..($sessions.Count - 2)])
            $json = ConvertTo-Json -InputObject $remaining -Depth 10
            Set-Content -Path $LogFile -Value $json -Encoding UTF8
            Write-Host "Session removed from log."
        }
    }

    Write-Host "Undo complete. $undone files processed." -ForegroundColor Cyan
}

Export-ModuleMember -Function Initialize-RenameLog, Add-RenameLogEntry, Save-RenameLog, Invoke-UndoRename
