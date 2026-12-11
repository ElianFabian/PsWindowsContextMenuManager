function New-WcmCondition {
    <#
    .SYNOPSIS
        Build a typed Shell AppliesTo condition.
    .DESCRIPTION
        Create a property comparison, or combine child conditions with AllOf or AnyOf.
        Script blocks execute in the caller's session and should contain only condition expressions.
    .PARAMETER Property
        Supported Shell property alias to compare.
    .PARAMETER Operator
        Comparison to apply to the property.
    .PARAMETER Value
        String for text properties, integer bytes for Size, or DateTime for date properties.
    .PARAMETER Equal
        Value to match exactly.
    .PARAMETER NotEqual
        Value that must not match.
    .PARAMETER GreaterThan
        Lower boundary, exclusive.
    .PARAMETER GreaterThanOrEqual
        Lower boundary, inclusive.
    .PARAMETER LessThan
        Upper boundary, exclusive.
    .PARAMETER LessThanOrEqual
        Upper boundary, inclusive.
    .PARAMETER StartsWith
        Text prefix to match.
    .PARAMETER EndsWith
        Text suffix to match.
    .PARAMETER Contains
        Text sequence to find.
    .PARAMETER AllOf
        Script block that emits one or more conditions combined with AND.
    .PARAMETER AnyOf
        Script block that emits one or more conditions combined with OR.
    .EXAMPLE
        New-WcmCondition -AllOf {
            New-WcmCondition -Property FileExtension -Equal '.png'
            New-WcmCondition -Property Size -GreaterThan 1MB
        }
    .EXAMPLE
        New-WcmCondition -Property DateModified -GreaterThan ([datetime]'2026-01-01T00:00:00')
    #>
    [CmdletBinding(DefaultParameterSetName = 'Comparison')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Comparison')]
        [Parameter(Mandatory, ParameterSetName = 'Equal')]
        [Parameter(Mandatory, ParameterSetName = 'NotEqual')]
        [Parameter(Mandatory, ParameterSetName = 'GreaterThan')]
        [Parameter(Mandatory, ParameterSetName = 'GreaterThanOrEqual')]
        [Parameter(Mandatory, ParameterSetName = 'LessThan')]
        [Parameter(Mandatory, ParameterSetName = 'LessThanOrEqual')]
        [Parameter(Mandatory, ParameterSetName = 'StartsWith')]
        [Parameter(Mandatory, ParameterSetName = 'EndsWith')]
        [Parameter(Mandatory, ParameterSetName = 'Contains')]
        [ValidateSet('FileExtension', 'FileName', 'ItemName', 'Size', 'DateCreated', 'DateModified')]
        [string] $Property,

        [Parameter(Mandatory, ParameterSetName = 'Comparison')]
        [ValidateSet('Equal', 'NotEqual', 'GreaterThan', 'GreaterThanOrEqual', 'LessThan', 'LessThanOrEqual', 'StartsWith', 'EndsWith', 'Contains')]
        [string] $Operator,

        [Parameter(Mandatory, ParameterSetName = 'Comparison')]
        [ValidateNotNull()]
        [object] $Value,

        [Parameter(Mandatory, ParameterSetName = 'Equal')]
        [ValidateNotNull()]
        [object] $Equal,

        [Parameter(Mandatory, ParameterSetName = 'NotEqual')]
        [ValidateNotNull()]
        [object] $NotEqual,

        [Parameter(Mandatory, ParameterSetName = 'GreaterThan')]
        [ValidateNotNull()]
        [object] $GreaterThan,

        [Parameter(Mandatory, ParameterSetName = 'GreaterThanOrEqual')]
        [ValidateNotNull()]
        [object] $GreaterThanOrEqual,

        [Parameter(Mandatory, ParameterSetName = 'LessThan')]
        [ValidateNotNull()]
        [object] $LessThan,

        [Parameter(Mandatory, ParameterSetName = 'LessThanOrEqual')]
        [ValidateNotNull()]
        [object] $LessThanOrEqual,

        [Parameter(Mandatory, ParameterSetName = 'StartsWith')]
        [ValidateNotNull()]
        [object] $StartsWith,

        [Parameter(Mandatory, ParameterSetName = 'EndsWith')]
        [ValidateNotNull()]
        [object] $EndsWith,

        [Parameter(Mandatory, ParameterSetName = 'Contains')]
        [ValidateNotNull()]
        [object] $Contains,

        [Parameter(Mandatory, ParameterSetName = 'AllOf')]
        [scriptblock] $AllOf,

        [Parameter(Mandatory, ParameterSetName = 'AnyOf')]
        [scriptblock] $AnyOf
    )
    if ($PSCmdlet.ParameterSetName -notin 'AllOf','AnyOf') {
        if ($PSCmdlet.ParameterSetName -ne 'Comparison') {
            $Operator = $PSCmdlet.ParameterSetName
            $Value = $PSBoundParameters[$Operator]
        }
        return [pscustomobject]@{
            PSTypeName = 'Wcm.MenuCondition'
            Kind       = 'Property'
            Property   = $Property
            Operator   = $Operator
            Value      = $Value
        }
    }
    if ($PSCmdlet.ParameterSetName -eq 'AllOf') {
        $block = $AllOf
    }
    else {
        $block = $AnyOf
    }
    $children = @(& $block)
    if (-not $children.Count -or @($children | Where-Object { $_.PSTypeNames -notcontains 'Wcm.MenuCondition' }).Count) {
        throw 'Condition blocks must emit one or more New-WcmCondition objects only.'
    }
    [pscustomobject]@{
        PSTypeName = 'Wcm.MenuCondition'
        Kind       = 'Group'
        Operator   = $PSCmdlet.ParameterSetName
        Children   = $children
    }
}
