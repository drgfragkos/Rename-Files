function ConvertTo-ContainerRegex {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ContainerSpec
    )

    if ($ContainerSpec -match '\*') {
        $idx = $ContainerSpec.IndexOf('*')
        $opening = [regex]::Escape($ContainerSpec.Substring(0, $idx))
        $closing = [regex]::Escape($ContainerSpec.Substring($idx + 1))
        return "$opening(\d+)$closing"
    }
    elseif ($ContainerSpec -match '\?') {
        $firstQ = $ContainerSpec.IndexOf('?')
        $lastQ  = $ContainerSpec.LastIndexOf('?')
        $qCount = $lastQ - $firstQ + 1
        $opening = [regex]::Escape($ContainerSpec.Substring(0, $firstQ))
        $closing = [regex]::Escape($ContainerSpec.Substring($lastQ + 1))
        return "$opening(\d{$qCount})$closing"
    }

    throw "Container spec must contain * or ? wildcards. Got: $ContainerSpec"
}

function Get-ContainerMatch {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ContainerRegex,
        [string]$ApproxPosition,
        [int]$PositionOffset = 0,
        [switch]$CaseSensitive
    )

    $regexOpts = [System.Text.RegularExpressions.RegexOptions]::None
    if (-not $CaseSensitive) {
        $regexOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    }

    $allMatches = [regex]::Matches($Name, $ContainerRegex, $regexOpts)
    if ($allMatches.Count -eq 0) { return $null }

    if ($ApproxPosition) {
        $parts = $ApproxPosition -split '-'
        $posStart = [Math]::Max(0, [int]$parts[0] - 1 - $PositionOffset)
        $posEnd   = [Math]::Max(0, [int]$parts[1] - 1 - $PositionOffset)

        foreach ($m in $allMatches) {
            if ($m.Index -ge $posStart -and $m.Index -le $posEnd) {
                return @{
                    Match     = $m
                    Number    = [int]$m.Groups[1].Value
                    RawDigits = $m.Groups[1].Value
                }
            }
        }
        return $null
    }

    $m = $allMatches[0]
    return @{
        Match     = $m
        Number    = [int]$m.Groups[1].Value
        RawDigits = $m.Groups[1].Value
    }
}

function Test-InRange {
    [CmdletBinding()]
    param(
        [int]$Number,
        $RangeStart,
        $RangeEnd
    )

    if ($null -ne $RangeStart -and $Number -lt $RangeStart) { return $false }
    if ($null -ne $RangeEnd   -and $Number -gt $RangeEnd)   { return $false }
    return $true
}

function Sort-FilesByIdentifier {
    [CmdletBinding()]
    param(
        [object[]]$Files,
        [string]$ContainerRegex,
        [string]$ApproxPosition,
        [switch]$CaseSensitive
    )

    if (-not $ContainerRegex) {
        return @($Files | Sort-Object Name)
    }

    $tagged = @($Files | ForEach-Object {
        $info = Get-ContainerMatch -Name $_.BaseName -ContainerRegex $ContainerRegex `
                    -ApproxPosition $ApproxPosition -CaseSensitive:$CaseSensitive
        [PSCustomObject]@{
            File      = $_
            Number    = if ($null -ne $info) { $info.Number } else { [int]::MaxValue }
            HasNumber = ($null -ne $info)
        }
    })

    $withNum    = @($tagged | Where-Object { $_.HasNumber }       | Sort-Object Number)
    $withoutNum = @($tagged | Where-Object { -not $_.HasNumber }  | Sort-Object { $_.File.Name })

    return @($withNum + $withoutNum) | ForEach-Object { $_.File }
}

function Invoke-ContainerArithmetic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ArithmeticSpec,
        [Parameter(Mandatory)][string]$ContainerRegex,
        [string]$ApproxPosition,
        [int]$PositionOffset = 0,
        [switch]$CaseSensitive
    )

    $info = Get-ContainerMatch -Name $Name -ContainerRegex $ContainerRegex `
                -ApproxPosition $ApproxPosition -PositionOffset $PositionOffset `
                -CaseSensitive:$CaseSensitive

    if ($null -eq $info) {
        return @{ Name = $Name; Changed = $false; Warning = $null }
    }

    $parsed = Parse-ArithmeticSpec -Spec $ArithmeticSpec
    $raw    = $info.RawDigits
    $num    = $info.Number
    $m      = $info.Match

    $newDigits = $null
    $warning   = $null

    switch ($parsed.Op) {
        'remove'   { $newDigits = '' }
        'zeros'    { $newDigits = '0' * $raw.Length }
        'add'      { $newDigits = [string]($num + $parsed.Value) }
        'subtract' {
            $result = $num - $parsed.Value
            if ($result -lt 0) {
                return @{ Name = $Name; Changed = $false; Warning = "Arithmetic result < 0 for '$Name' ($num - $($parsed.Value) = $result). Skipped." }
            }
            $newDigits = [string]$result
        }
        'multiply' { $newDigits = [string]($num * $parsed.Value) }
        'set'      { $newDigits = [string]$parsed.Value }
    }

    # Reconstruct: text before match + opening + newDigits + closing + text after match
    $matchFull = $m.Value
    $groupVal  = $m.Groups[1].Value
    $groupStart = $m.Groups[1].Index - $m.Index
    $before    = $matchFull.Substring(0, $groupStart)
    $after     = $matchFull.Substring($groupStart + $groupVal.Length)
    $replacement = "$before$newDigits$after"

    $newName = $Name.Substring(0, $m.Index) + $replacement + $Name.Substring($m.Index + $m.Length)

    return @{ Name = $newName; Changed = ($newName -ne $Name); Warning = $warning }
}

function Parse-ArithmeticSpec {
    [CmdletBinding()]
    param([string]$Spec)

    if ($Spec -eq '')  { return @{ Op = 'remove' } }
    if ($Spec -eq '0') { return @{ Op = 'zeros' } }
    if ($Spec -match '^\+(\d+)$')  { return @{ Op = 'add';      Value = [int]$Matches[1] } }
    if ($Spec -match '^-(\d+)$')   { return @{ Op = 'subtract'; Value = [int]$Matches[1] } }
    if ($Spec -match '^\*(\d+)$')  { return @{ Op = 'multiply'; Value = [int]$Matches[1] } }
    if ($Spec -match '^(\d+)$')    { return @{ Op = 'set';      Value = [int]$Matches[1] } }

    throw "Invalid arithmetic spec: '$Spec'. Expected +N, -N, *N, N, 0, or empty string."
}

Export-ModuleMember -Function ConvertTo-ContainerRegex, Get-ContainerMatch, Test-InRange,
                              Sort-FilesByIdentifier, Invoke-ContainerArithmetic, Parse-ArithmeticSpec
