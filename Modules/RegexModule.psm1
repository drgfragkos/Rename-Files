function Strip-AngleBrackets {
    <#
    .SYNOPSIS
        Strips surrounding << >> delimiters from a regex string.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Value
    )

    $result = $Value.Trim()
    if ($result.StartsWith('<<') -and $result.EndsWith('>>')) {
        $result = $result.Substring(2, $result.Length - 4)
    }
    return $result
}

function Invoke-RegexReplace {
    <#
    .SYNOPSIS
        Applies regex find/replace on a string. Supports <<>> delimiters.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$FindWhat,
        [string]$ReplaceWith = '',
        [switch]$CaseSensitive
    )

    $pattern     = Strip-AngleBrackets -Value $FindWhat
    $replacement = Strip-AngleBrackets -Value $ReplaceWith

    $regexOpts = [System.Text.RegularExpressions.RegexOptions]::None
    if (-not $CaseSensitive) {
        $regexOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    }

    try {
        $newName = [regex]::Replace($Name, $pattern, $replacement, $regexOpts)
        return @{
            Name    = $newName
            Changed = ($newName -ne $Name)
            Warning = $null
        }
    }
    catch {
        return @{
            Name    = $Name
            Changed = $false
            Warning = "Regex error on '$Name': $($_.Exception.Message)"
        }
    }
}

Export-ModuleMember -Function Strip-AngleBrackets, Invoke-RegexReplace
