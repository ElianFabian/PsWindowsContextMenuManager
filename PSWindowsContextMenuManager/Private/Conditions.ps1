<#
.SYNOPSIS
Compiles a validated condition tree to Shell Advanced Query Syntax (AQS).
.PARAMETER Condition
Condition object produced by New-WcmCondition.
.OUTPUTS
AQS condition string.
#>
function ConvertTo-WcmAqs {
    param(
        [Parameter(Mandatory)]
        $Condition
    )
    if ($Condition.PSTypeNames -notcontains 'Wcm.MenuCondition') {
        throw 'AppliesTo must be created with New-WcmCondition.'
    }
    if ($Condition.Kind -eq 'Group') {
        if ($Condition.Operator -notin 'AllOf','AnyOf' -or -not $Condition.Children.Count) { throw 'Invalid condition group.' }
        $parts = @($Condition.Children | ForEach-Object { ConvertTo-WcmAqs $_ })
        if ($Condition.Operator -eq 'AllOf') {
            $joiner = ' AND '
        }
        else {
            $joiner = ' OR '
        }
        return '(' + ($parts -join $joiner) + ')'
    }
    if ($Condition.Kind -ne 'Property') { throw 'Invalid condition node.' }
    $properties = @{
        FileExtension = 'System.FileExtension'
        FileName      = 'System.FileName'
        ItemName      = 'System.ItemName'
        Size          = 'System.Size'
        DateCreated   = 'System.DateCreated'
        DateModified  = 'System.DateModified'
    }
    $operators = @{
        Equal              = '='
        NotEqual           = '<>'
        GreaterThan        = '>'
        GreaterThanOrEqual = '>='
        LessThan           = '<'
        LessThanOrEqual    = '<='
        StartsWith         = '~<'
        EndsWith           = '~>'
        Contains           = '~='
    }
    if (-not $properties.ContainsKey($Condition.Property) -or -not $operators.ContainsKey($Condition.Operator)) { throw 'Invalid condition property or operator.' }
    $value = $Condition.Value
    $textProperties = @('FileExtension', 'FileName', 'ItemName')
    $dateProperties = @('DateCreated', 'DateModified')
    $numericOperators = @('Equal', 'NotEqual', 'GreaterThan', 'GreaterThanOrEqual', 'LessThan', 'LessThanOrEqual')

    if ($Condition.Property -eq 'Size') {
        $integerTypes = @(
            [sbyte], [byte], [int16], [uint16], [int32], [uint32], [int64], [uint64]
        )
        if ($value.GetType() -notin $integerTypes -or $Condition.Operator -notin $numericOperators) {
            throw 'Size conditions require an integer value and a numeric comparison operator.'
        }
        $value = $value.ToString([Globalization.CultureInfo]::InvariantCulture)
    }
    elseif ($Condition.Property -in $dateProperties) {
        if ($Condition.Operator -notin $numericOperators) {
            throw 'Date conditions require a date comparison operator.'
        }
        if ($value -is [datetime]) {
            $value = $value.ToString('yyyy-MM-ddTHH:mm:ssK', [Globalization.CultureInfo]::InvariantCulture)
        }
        elseif ($value -is [datetimeoffset]) {
            $value = $value.ToString("yyyy-MM-ddTHH:mm:sszzz", [Globalization.CultureInfo]::InvariantCulture)
        }
        else {
            throw 'DateCreated and DateModified conditions require a DateTime or DateTimeOffset value.'
        }
    }
    elseif ($Condition.Property -in $textProperties) {
        if ($value -isnot [string]) {
            throw 'FileExtension, FileName, and ItemName conditions require a string value.'
        }
        if ($value.Contains([char]0)) {
            throw 'AQS string values cannot contain null characters.'
        }
        $value = '"' + $value.Replace('"', '""') + '"'
    }
    "$($properties[$Condition.Property]):$($operators[$Condition.Operator])$value"
}
