function Remove-StringPrefix {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Prefix,
        [switch]$CaseSensitive
    )

    $comparison = if ($CaseSensitive) {
        [System.StringComparison]::Ordinal
    } else {
        [System.StringComparison]::OrdinalIgnoreCase
    }

    if ($Name.StartsWith($Prefix, $comparison)) {
        $removed = $Prefix.Length
        $newName = $Name.Substring($removed)
        return @{ Name = $newName; Changed = $true; CharsRemoved = $removed }
    }

    return @{ Name = $Name; Changed = $false; CharsRemoved = 0 }
}

function Remove-StringSuffix {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Suffix,
        [switch]$CaseSensitive
    )

    $comparison = if ($CaseSensitive) {
        [System.StringComparison]::Ordinal
    } else {
        [System.StringComparison]::OrdinalIgnoreCase
    }

    if ($Name.EndsWith($Suffix, $comparison)) {
        $newName = $Name.Substring(0, $Name.Length - $Suffix.Length)
        return @{ Name = $newName; Changed = $true }
    }

    return @{ Name = $Name; Changed = $false }
}

function Remove-VersionSuffix {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name
    )

    # Matches: space/dash/underscore, then V or v, optional space, then digits with optional .digit groups
    # e.g. " V1.0", "_v2", "-v 1.0.1", " v1.0"
    $pattern = '[ \-_][Vv]\s?\d+(\.\d+)*$'

    $newName = $Name -replace $pattern, ''

    return @{
        Name    = $newName
        Changed = ($newName -ne $Name)
    }
}

Export-ModuleMember -Function Remove-StringPrefix, Remove-StringSuffix, Remove-VersionSuffix
