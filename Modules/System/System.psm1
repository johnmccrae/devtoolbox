#Requires -Version 5.1
<#
.SYNOPSIS
    Windows system information and configuration functions.
.DESCRIPTION
    Get-MonitorDetail       - Reports physical monitor details via WMI.
    Get-VideoHardwareStatus - Returns current allow/deny state of camera and microphone.
    Set-VideoHardware       - Enables or disables the system camera and microphone (requires elevation).
    Get-PendingReboot       - Checks multiple registry hives to determine if a reboot is pending.
    Get-DiskSpaceStatus     - Reports free disk space with tiered warning thresholds.
#>

function Get-MonitorDetail {
    <#
    .SYNOPSIS
        Returns physical monitor information (manufacturer, name, serial, manufacture date) via WMI.
    .EXAMPLE
        Get-MonitorDetail | Format-Table
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param()

    $decodeBytes = {
        param([object]$bytes)
        if ($bytes -is [System.Array]) {
            [System.Text.Encoding]::ASCII.GetString([byte[]]$bytes).Trim([char]0)
        }
        else {
            'Not Found'
        }
    }

    try {
        $monitors = Get-CimInstance -ClassName WmiMonitorID -Namespace 'root\wmi' -ErrorAction Stop
    }
    catch {
        Write-Warning "Could not query WMI monitor data: $_"
        return
    }

    foreach ($monitor in $monitors) {
        [PSCustomObject]@{
            Manufacturer      = & $decodeBytes $monitor.ManufacturerName
            Name              = & $decodeBytes $monitor.UserFriendlyName
            SerialNumber      = & $decodeBytes $monitor.SerialNumberID
            WeekOfManufacture = $monitor.WeekOfManufacture
            YearOfManufacture = $monitor.YearOfManufacture
        }
    }
}

function Get-VideoHardwareStatus {
    <#
    .SYNOPSIS
        Returns the current Allow/Deny state of the system camera and microphone.
    .EXAMPLE
        Get-VideoHardwareStatus
        # Returns: PSCustomObject with Microphone and Camera properties ('Allow' or 'Deny').
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $base = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'

    try {
        [PSCustomObject]@{
            Microphone = Get-ItemPropertyValue -Path "$base\microphone" -Name 'Value' -ErrorAction Stop
            Camera     = Get-ItemPropertyValue -Path "$base\webcam"     -Name 'Value' -ErrorAction Stop
        }
    }
    catch {
        Write-Warning "Could not read hardware consent store: $_"
    }
}

function Set-VideoHardware {
    <#
    .SYNOPSIS
        Enables or disables the system camera and microphone via the Windows consent store.
    .DESCRIPTION
        Writes to HKLM, so requires an elevated (Administrator) PowerShell session.
        Supports -WhatIf and -Confirm.
    .PARAMETER Action
        'Enable' sets both devices to Allow; 'Disable' sets them to Deny.
    .EXAMPLE
        Set-VideoHardware -Action Disable
    .EXAMPLE
        Set-VideoHardware -Action Enable -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Enable', 'Disable')]
        [string]$Action
    )

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )
    if (-not $isAdmin) {
        throw "Set-VideoHardware requires an elevated PowerShell session. Run as Administrator."
    }

    $base  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
    $value = if ($Action -eq 'Enable') { 'Allow' } else { 'Deny' }

    if ($PSCmdlet.ShouldProcess("Microphone and Camera", "$Action (set to $value)")) {
        Set-ItemProperty -Path "$base\microphone" -Name 'Value' -Value $value
        Set-ItemProperty -Path "$base\webcam"     -Name 'Value' -Value $value
        Write-Verbose "Camera and Microphone set to: $value"
    }
}

function Get-PendingReboot {
    <#
    .SYNOPSIS
        Inspects the local machine's registry to determine if a reboot is pending.
    .DESCRIPTION
        Checks Component Based Servicing, Windows Update, Pending File Rename Operations,
        domain join pending, and computer rename pending — returning a single summary object.
    .EXAMPLE
        Get-PendingReboot
    .EXAMPLE
        if ((Get-PendingReboot).RebootPending) { Restart-Computer -Force }
    .OUTPUTS
        PSCustomObject: Computer, CBServicing, WindowsUpdate, PendComputerRename,
                        PendFileRename, PendFileRenVal, RebootPending
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    try {
        $HKLM   = [UInt32]'0x80000002'
        $WMIReg = [WMIClass]"\\$env:COMPUTERNAME\root\default:StdRegProv"

        $CBSPending  = ($WMIReg.EnumKey($HKLM, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\').sNames) -contains 'RebootPending'
        $WUAUPending = ($WMIReg.EnumKey($HKLM, 'SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\').sNames)  -contains 'RebootRequired'

        $PFROResult  = $WMIReg.GetMultiStringValue($HKLM, 'SYSTEM\CurrentControlSet\Control\Session Manager\', 'PendingFileRenameOperations')
        $PFROValue   = $PFROResult.sValue

        $Netlogon    = $WMIReg.EnumKey($HKLM, 'SYSTEM\CurrentControlSet\Services\Netlogon').sNames
        $PendDomJoin = ($Netlogon -contains 'JoinDomain') -or ($Netlogon -contains 'AvoidSpnSet')

        $ActiveName  = $WMIReg.GetStringValue($HKLM, 'SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName\', 'ComputerName').sValue
        $PendingName = $WMIReg.GetStringValue($HKLM, 'SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName\',       'ComputerName').sValue

        $CompPendRen = ($ActiveName -ne $PendingName) -or $PendDomJoin

        [PSCustomObject]@{
            Computer           = $env:COMPUTERNAME
            CBServicing        = $CBSPending
            WindowsUpdate      = $WUAUPending
            PendComputerRename = $CompPendRen
            PendFileRename     = [bool]$PFROValue
            PendFileRenVal     = $PFROValue
            RebootPending      = ($CBSPending -or $WUAUPending -or [bool]$PFROValue -or $CompPendRen)
        }
    }
    catch {
        Write-Warning "Get-PendingReboot encountered an error: $_"
    }
}

function Get-DiskSpaceStatus {
    <#
    .SYNOPSIS
        Reports free disk space with tiered warning thresholds based on disk size.
    .DESCRIPTION
        Applies different warning thresholds to large, medium, and small drives.
        A 'Warning' status means free space is below BOTH the percent AND absolute threshold.
    .PARAMETER ExcludeDriveLetters
        Drive letters to skip. Defaults to A and B (floppy legacy).
    .EXAMPLE
        Get-DiskSpaceStatus | Where-Object Status -eq Warning
    .EXAMPLE
        Get-DiskSpaceStatus -ExcludeDriveLetters @('A','B','D')
    .OUTPUTS
        PSCustomObject[]: Drive, Label, TotalGB, FreeGB, FreePct, Status
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param(
        [string[]]$ExcludeDriveLetters = @('A', 'B'),

        # Large disk (>= 10 TB): warn if free < 1% OR < 100 GB
        [double]$LargeDiskThresholdGB  = 10240,
        [double]$LargeDiskWarningPct   = 1,
        [double]$LargeDiskWarningGB    = 100,

        # Medium disk (>= 3 TB): warn if free < 5% OR < 50 GB
        [double]$MediumDiskThresholdGB = 3072,
        [double]$MediumDiskWarningPct  = 5,
        [double]$MediumDiskWarningGB   = 50,

        # Small disk (< 3 TB): warn if free < 10% OR < 2 GB
        [double]$SmallDiskWarningPct   = 10,
        [double]$SmallDiskWarningGB    = 2
    )

    $volumes = Get-Volume | Where-Object {
        $_.DriveLetter -and $_.DriveLetter -notin $ExcludeDriveLetters -and $_.Size -gt 0
    }

    foreach ($vol in $volumes) {
        $totalGB = [math]::Round($vol.Size          / 1GB, 2)
        $freeGB  = [math]::Round($vol.SizeRemaining / 1GB, 2)
        $freePct = [math]::Round(($vol.SizeRemaining / $vol.Size) * 100, 1)

        $threshold = if ($totalGB -ge $LargeDiskThresholdGB) {
            @{ Pct = $LargeDiskWarningPct;  GB = $LargeDiskWarningGB }
        }
        elseif ($totalGB -ge $MediumDiskThresholdGB) {
            @{ Pct = $MediumDiskWarningPct; GB = $MediumDiskWarningGB }
        }
        else {
            @{ Pct = $SmallDiskWarningPct;  GB = $SmallDiskWarningGB }
        }

        [PSCustomObject]@{
            Drive  = $vol.DriveLetter
            Label  = $vol.FileSystemLabel
            TotalGB = $totalGB
            FreeGB  = $freeGB
            FreePct = $freePct
            Status  = if ($freePct -lt $threshold.Pct -or $freeGB -lt $threshold.GB) { 'Warning' } else { 'OK' }
        }
    }
}

Export-ModuleMember -Function @(
    'Get-MonitorDetail',
    'Get-VideoHardwareStatus',
    'Set-VideoHardware',
    'Get-PendingReboot',
    'Get-DiskSpaceStatus'
)
