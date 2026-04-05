function Invoke-StringTrim {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [switch]$Trim,
        [switch]$LTrim,
        [switch]$RTrim,
        [switch]$ATrim,
        [switch]$BTrim,
        [string]$ReplaceTrimChar
    )

    $result = $Name

    # -trim: leading and trailing spaces
    if ($Trim) {
        $result = $result.Trim()
    }

    # -ltrim: leading spaces only
    if ($LTrim) {
        $result = $result.TrimStart()
    }

    # -rtrim: trailing spaces only
    if ($RTrim) {
        $result = $result.TrimEnd()
    }

    # -atrim: remove ALL spaces everywhere
    if ($ATrim) {
        $result = $result -replace ' ', ''
    }

    # -btrim: remove spaces between first and last characters, preserve leading/trailing
    if ($BTrim) {
        $trimmed = $result.TrimStart()
        $leadingSpaces = $result.Length - $trimmed.Length
        $leading = $result.Substring(0, $leadingSpaces)

        $trimmed2 = $result.TrimEnd()
        $trailingSpaces = $result.Length - $trimmed2.Length
        $trailing = if ($trailingSpaces -gt 0) { $result.Substring($result.Length - $trailingSpaces) } else { '' }

        $middle = $result.Substring($leadingSpaces, $result.Length - $leadingSpaces - $trailingSpaces)
        $middle = $middle -replace ' ', ''

        $result = "$leading$middle$trailing"
    }

    # -replacetrim: replace all spaces with given character
    if ($ReplaceTrimChar) {
        $result = $result -replace ' ', $ReplaceTrimChar
    }

    return @{
        Name    = $result
        Changed = ($result -ne $Name)
    }
}

Export-ModuleMember -Function Invoke-StringTrim
