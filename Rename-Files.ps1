<#
.SYNOPSIS
    Versatile batch file renaming tool with modular operations.

.DESCRIPTION
    Rename-Files.ps1 supports arithmetic on embedded numeric identifiers, prefix/suffix
    removal, version stripping, sequence insertion, regex find/replace, multiple trim
    modes, range filtering, dry-run preview, logging, and undo.

    Designed for PowerShell 7+ with best-effort PowerShell 5.1 compatibility.

.PARAMETER range_start
    Only process files whose container number >= this value.

.PARAMETER range_end
    Only process files whose container number <= this value.

.PARAMETER container
    Pattern describing the numeric identifier in filenames.
    Use * for any-length digits, ? for exactly one digit each.
    Examples: "(*)" "[*]" "-?-" "-??-"

.PARAMETER filetype
    File extension to target (without dot). Default: "pdf"

.PARAMETER approx_position
    Character range (e.g., "1-5") where the container is expected in the filename.

.PARAMETER arithmetic
    Operation on the container number: "+N", "-N", "*N", "N" (set), "" (remove), "0" (zero-fill).

.PARAMETER rmsuffix
    Literal string to remove from end of basename.

.PARAMETER rmprefix
    Literal string to remove from start of basename.

.PARAMETER addseq
    Insert a numbered sequence. CSV format: "position,(x),start,end,padding,extra_zeros"

.PARAMETER rmver
    Remove version suffixes like " V1.0", "_v2", "-v1.0.1".

.PARAMETER regexfindwhat
    Regex pattern for find/replace (wrap in <<>>). e.g. '<<\s+>>'

.PARAMETER regexreplacewith
    Replacement string for regex (wrap in <<>>). e.g. '<<_>>'

.PARAMETER regex
    Regex filter to select only matching files (wrap in <<>>).

.PARAMETER trim
    Trim leading and trailing spaces.

.PARAMETER ltrim
    Trim leading spaces.

.PARAMETER rtrim
    Trim trailing spaces.

.PARAMETER atrim
    Remove ALL spaces.

.PARAMETER btrim
    Remove spaces between first and last non-space characters only.

.PARAMETER replacetrim
    Replace all spaces with the given character. e.g. "-"

.PARAMETER Recurse
    Process files in subdirectories.

.PARAMETER LogFile
    Path to the JSON rename log. Default: "rename_log.json"

.PARAMETER Undo
    Undo the most recent rename session from the log.

.PARAMETER CaseSensitive
    Use case-sensitive matching for container, prefix, suffix.

.PARAMETER DryRun
    Preview renames without executing.

.EXAMPLE
    ./Rename-Files.ps1 -container "(*)" -arithmetic "-1" -rmver -filetype pdf -DryRun

.EXAMPLE
    ./Rename-Files.ps1 -rmprefix "meta - " -rmsuffix " v1.0" -filetype pdf

.EXAMPLE
    ./Rename-Files.ps1 -Undo
	
	AUTHOR:
	(c) 2025 @drgfragkos
#>

[CmdletBinding()]
param(
    $range_start     = $null,
    $range_end       = $null,
    [string]$container,
    [string]$filetype       = "pdf",
    [string]$approx_position,
    [string]$arithmetic,
    [string]$rmsuffix,
    [string]$rmprefix,
    [string]$addseq,
    [switch]$rmver,
    [string]$regexfindwhat,
    [string]$regexreplacewith,
    [string]$regex,
    [switch]$trim,
    [switch]$ltrim,
    [switch]$rtrim,
    [switch]$atrim,
    [switch]$btrim,
    [string]$replacetrim,
    [switch]$Recurse,
    [string]$LogFile        = "rename_log.json",
    [switch]$Undo,
    [switch]$CaseSensitive,
    [switch]$DryRun
)

# -- Load modules --------------------------------------------------------------
$modulePath = Join-Path $PSScriptRoot 'Modules'
Import-Module (Join-Path $modulePath 'FileFilterModule.psm1')       -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'ContainerModule.psm1')        -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'PrefixSuffixModule.psm1')     -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'StringTrimModule.psm1')       -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'SequenceModule.psm1')         -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'RegexModule.psm1')            -Force -DisableNameChecking
Import-Module (Join-Path $modulePath 'LogUndoModule.psm1')          -Force -DisableNameChecking

# -- Undo mode -----------------------------------------------------------------
if ($Undo) {
    Invoke-UndoRename -LogFile $LogFile -DryRun:$DryRun
    return
}

# -- Validate parameters ------------------------------------------------------
$hasArithmetic = $PSBoundParameters.ContainsKey('arithmetic')
$hasContainer  = $PSBoundParameters.ContainsKey('container') -and $container -ne ''

# If arithmetic is requested but no container, default to (*)
if ($hasArithmetic -and -not $hasContainer) {
    $container = '(*)'
    $hasContainer = $true
}

# Build container regex if container is specified
$containerRegex = $null
if ($hasContainer) {
    $containerRegex = ConvertTo-ContainerRegex -ContainerSpec $container
    Write-Verbose "Container regex: $containerRegex"
}

# Parse addseq if provided
$seqSpec = $null
if ($addseq) {
    $seqSpec = Parse-AddSeqSpec -Spec $addseq
}

# -- Gather files --------------------------------------------------------------
$files = Get-TargetFiles -Path "." -FileType $filetype -Recurse:$Recurse -RegexFilter $regex

if ($files.Count -eq 0) {
    Write-Host "No matching .$filetype files found." -ForegroundColor Yellow
    return
}

Write-Host "Found $($files.Count) .$filetype file(s)." -ForegroundColor Cyan

# -- Filter by range ----------------------------------------------------------
if ($containerRegex -and ($null -ne $range_start -or $null -ne $range_end)) {
    $beforeCount = $files.Count
    $files = @($files | Where-Object {
        $info = Get-ContainerMatch -Name $_.BaseName -ContainerRegex $containerRegex `
                    -ApproxPosition $approx_position -CaseSensitive:$CaseSensitive
        if ($null -eq $info) { return $false }
        Test-InRange -Number $info.Number -RangeStart $range_start -RangeEnd $range_end
    })
    $filtered = $beforeCount - $files.Count
    if ($filtered -gt 0) {
        Write-Host "  Filtered out $filtered file(s) outside range." -ForegroundColor DarkGray
    }
}

if ($files.Count -eq 0) {
    Write-Host "No files remain after range filter." -ForegroundColor Yellow
    return
}

# -- Sort files ----------------------------------------------------------------
if ($containerRegex) {
    $files = @(Sort-FilesByIdentifier -Files $files -ContainerRegex $containerRegex `
                    -ApproxPosition $approx_position -CaseSensitive:$CaseSensitive)
}
else {
    $files = @($files | Sort-Object Name)
}

# -- Process each file --------------------------------------------------------
$log = Initialize-RenameLog -LogFile $LogFile
$renameCount   = 0
$warningCount  = 0
$skipCount     = 0

for ($i = 0; $i -lt $files.Count; $i++) {
    $file      = $files[$i]
    $baseName  = $file.BaseName
    $extension = $file.Extension        # includes the dot
    $current   = $baseName
    $changed   = $false
    $posOffset = 0                      # tracks chars removed from start for approx_position adjustment

    # -- Step 1: Remove prefix ---------------------------------------------
    if ($rmprefix) {
        $r = Remove-StringPrefix -Name $current -Prefix $rmprefix -CaseSensitive:$CaseSensitive
        if ($r.Changed) {
            $current   = $r.Name
            $posOffset = $r.CharsRemoved
            $changed   = $true
        }
    }

    # -- Step 2: Remove suffix ---------------------------------------------
    if ($rmsuffix) {
        $r = Remove-StringSuffix -Name $current -Suffix $rmsuffix -CaseSensitive:$CaseSensitive
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Step 3: Remove version suffix -------------------------------------
    if ($rmver) {
        $r = Remove-VersionSuffix -Name $current
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Step 4: Container arithmetic (with adjusted position) -------------
    if ($hasArithmetic -and $containerRegex) {
        $r = Invoke-ContainerArithmetic -Name $current -ArithmeticSpec $arithmetic `
                -ContainerRegex $containerRegex -ApproxPosition $approx_position `
                -PositionOffset $posOffset -CaseSensitive:$CaseSensitive
        if ($r.Warning) {
            Write-Warning $r.Warning
            $warningCount++
        }
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Step 5: Add sequence ----------------------------------------------
    if ($seqSpec) {
        # Adjust insertion position for removed prefix
        $adjustedSpec = $seqSpec.Clone()
        $adjustedSpec.Position = [Math]::Max(1, $seqSpec.Position - $posOffset)

        $r = Add-FileSequence -Name $current -SeqSpec $adjustedSpec `
                -FileIndex $i -TotalFiles $files.Count
        if ($r.Warning) {
            Write-Warning $r.Warning
            $warningCount++
        }
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Step 6: Regex find/replace ----------------------------------------
    if ($regexfindwhat) {
        $replaceVal = if ($regexreplacewith) { $regexreplacewith } else { '<<>>' }
        $r = Invoke-RegexReplace -Name $current -FindWhat $regexfindwhat `
                -ReplaceWith $replaceVal -CaseSensitive:$CaseSensitive
        if ($r.Warning) {
            Write-Warning $r.Warning
            $warningCount++
        }
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Step 7: Trim operations -------------------------------------------
    $anyTrim = $trim -or $ltrim -or $rtrim -or $atrim -or $btrim -or $replacetrim
    if ($anyTrim) {
        $r = Invoke-StringTrim -Name $current -Trim:$trim -LTrim:$ltrim -RTrim:$rtrim `
                -ATrim:$atrim -BTrim:$btrim -ReplaceTrimChar $replacetrim
        if ($r.Changed) { $current = $r.Name; $changed = $true }
    }

    # -- Rename ------------------------------------------------------------
    if (-not $changed) { continue }

    $newFileName = "$current$extension"
    $newPath     = Join-Path $file.DirectoryName $newFileName

    # Collision check
    if ($newFileName -ne $file.Name -and (Test-Path -LiteralPath $newPath)) {
        Write-Warning "  COLLISION: '$newFileName' already exists. Skipping '$($file.Name)'."
        $skipCount++
        continue
    }

    if ($newFileName -eq $file.Name) { continue }

    if ($DryRun) {
        Write-Host "  [DryRun] $($file.Name)" -ForegroundColor Yellow
        Write-Host "        -> $newFileName" -ForegroundColor Green
    }
    else {
        try {
            Rename-Item -LiteralPath $file.FullName -NewName $newFileName -ErrorAction Stop
            Write-Host "  Renamed: $($file.Name)" -ForegroundColor White
            Write-Host "       -> $newFileName" -ForegroundColor Green
            Add-RenameLogEntry -Log $log -OldPath $file.FullName -NewPath $newPath
        }
        catch {
            Write-Warning "  FAILED to rename '$($file.Name)': $($_.Exception.Message)"
            $warningCount++
            continue
        }
    }
    $renameCount++
}

# -- Summary -------------------------------------------------------------------
Write-Host ""
Write-Host "====================================================================" -ForegroundColor Cyan
$label = if ($DryRun) { "Would rename" } else { "Renamed" }
Write-Host "  $label`: $renameCount file(s)" -ForegroundColor Cyan
if ($skipCount -gt 0)    { Write-Host "  Skipped (collision): $skipCount" -ForegroundColor Yellow }
if ($warningCount -gt 0) { Write-Host "  Warnings: $warningCount" -ForegroundColor Yellow }
Write-Host "====================================================================" -ForegroundColor Cyan

# Save log
if (-not $DryRun) {
    Save-RenameLog -Log $log
}
