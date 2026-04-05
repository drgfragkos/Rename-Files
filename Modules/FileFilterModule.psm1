function Get-TargetFiles {
    [CmdletBinding()]
    param(
        [string]$Path = ".",
        [string]$FileType = "pdf",
        [switch]$Recurse,
        [string]$RegexFilter
    )

    $filter = "*.$FileType"
    $params = @{ Path = $Path; Filter = $filter; File = $true }
    if ($Recurse) { $params['Recurse'] = $true }

    $files = @(Get-ChildItem @params)

    if ($RegexFilter) {
        $pattern = $RegexFilter -replace '^<<', '' -replace '>>$', ''
        $files = @($files | Where-Object { $_.BaseName -match $pattern })
    }

    return $files
}

Export-ModuleMember -Function Get-TargetFiles
