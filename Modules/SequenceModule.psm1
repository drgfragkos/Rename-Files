function Parse-AddSeqSpec {
    <#
    .SYNOPSIS
        Parses the -addseq CSV string: "position,container,start,end,padding,extra_zeros"
    .EXAMPLE
        Parse-AddSeqSpec -Spec "8,(x),3,,true,2"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Spec
    )

    # Split on comma, respecting that some fields may be empty
    $parts = $Spec -split ','
    if ($parts.Count -lt 3) {
        throw "addseq requires at least 3 fields: position,container,start. Got: $Spec"
    }

    $position  = [int]$parts[0]
    $container = $parts[1]
    $seqStart  = [int]$parts[2]
    $seqEnd    = if ($parts.Count -ge 4 -and $parts[3] -ne '') { [int]$parts[3] } else { $null }
    $padding   = if ($parts.Count -ge 5 -and $parts[4] -ne '') {
        $parts[4].Trim().ToLower() -in @('true', '1', 'yes')
    } else { $true }   # default true
    $extraZeros = if ($parts.Count -ge 6 -and $parts[5] -ne '') { [int]$parts[5] } else { 0 }

    # Parse container: find 'x' placeholder
    $xIdx = $container.IndexOf('x')
    if ($xIdx -lt 0) {
        throw "addseq container must contain 'x' placeholder. Got: $container"
    }
    $seqPrefix = $container.Substring(0, $xIdx)
    $seqSuffix = $container.Substring($xIdx + 1)

    return @{
        Position  = $position
        SeqPrefix = $seqPrefix
        SeqSuffix = $seqSuffix
        SeqStart  = $seqStart
        SeqEnd    = $seqEnd
        Padding   = $padding
        ExtraZeros = $extraZeros
    }
}

function Format-SeqNumber {
    <#
    .SYNOPSIS
        Formats a sequence number with optional padding and extra leading zeros.
    #>
    [CmdletBinding()]
    param(
        [int]$Number,
        [int]$MaxNumber,
        [bool]$Padding = $true,
        [int]$ExtraZeros = 0
    )

    $formatted = [string]$Number

    if ($Padding) {
        $maxDigits = ([string]$MaxNumber).Length
        $formatted = $formatted.PadLeft($maxDigits, '0')
    }

    if ($ExtraZeros -gt 0) {
        $formatted = ('0' * $ExtraZeros) + $formatted
    }

    return $formatted
}

function Add-FileSequence {
    <#
    .SYNOPSIS
        Applies a sequence insertion to a filename at a specific character position.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][hashtable]$SeqSpec,
        [Parameter(Mandatory)][int]$FileIndex,
        [Parameter(Mandatory)][int]$TotalFiles
    )

    $seqNumber = $SeqSpec.SeqStart + $FileIndex

    # Check if sequence exceeds end
    if ($null -ne $SeqSpec.SeqEnd -and $seqNumber -gt $SeqSpec.SeqEnd) {
        return @{ Name = $Name; Changed = $false; Warning = "Sequence number $seqNumber exceeds end $($SeqSpec.SeqEnd). Skipped." }
    }

    # Determine max number for padding
    $maxNum = if ($null -ne $SeqSpec.SeqEnd) {
        $SeqSpec.SeqEnd
    } else {
        $SeqSpec.SeqStart + $TotalFiles - 1
    }

    $formatted = Format-SeqNumber -Number $seqNumber -MaxNumber $maxNum `
                                  -Padding $SeqSpec.Padding -ExtraZeros $SeqSpec.ExtraZeros

    $insertion = "$($SeqSpec.SeqPrefix)$formatted$($SeqSpec.SeqSuffix)"

    # Insert at character position (1-based in spec, 0-based internally)
    $pos = [Math]::Min($SeqSpec.Position - 1, $Name.Length)
    $pos = [Math]::Max(0, $pos)

    $newName = $Name.Insert($pos, $insertion)

    return @{ Name = $newName; Changed = $true; Warning = $null }
}

Export-ModuleMember -Function Parse-AddSeqSpec, Format-SeqNumber, Add-FileSequence
