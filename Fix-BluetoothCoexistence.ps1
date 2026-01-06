<#
.SYNOPSIS
    Fixes Bluetooth coexistence issues on Intel combo WiFi/Bluetooth adapters.

.DESCRIPTION
    This script optimizes Windows and Intel adapter settings to reduce 2.4GHz
    interference between WiFi and Bluetooth, fixing trackpad/mouse stutter when
    using Bluetooth audio.

    Changes applied:
    - Sets WiFi preferred band to 5GHz
    - Reduces roaming aggressiveness to lowest
    - Disables USB selective suspend for Bluetooth stability
    - Reduces WiFi transmit power to minimize interference

.PARAMETER WhatIf
    Shows what changes would be made without applying them.

.PARAMETER Revert
    Reverts settings to Windows defaults.

.PARAMETER WiFiAdapterName
    Name of the WiFi adapter. Auto-detected if not specified.

.EXAMPLE
    .\Fix-BluetoothCoexistence.ps1
    Applies all fixes with auto-detected settings.

.EXAMPLE
    .\Fix-BluetoothCoexistence.ps1 -WhatIf
    Shows what would be changed without applying.

.EXAMPLE
    .\Fix-BluetoothCoexistence.ps1 -Revert
    Reverts all settings to defaults.

.NOTES
    Author: Community
    Requires: Administrator privileges
    Version: 1.0.0
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$Revert,
    [string]$WiFiAdapterName
)

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"

# Configuration - using array of hashtables for reliable iteration
$Settings = @(
    @{
        Name = "PreferredBand"
        DisplayName = "Preferred Band"
        FixValue = "3. Prefer 5GHz band"
        DefaultValue = "1. No Preference"
    },
    @{
        Name = "RoamingAggressiveness"
        DisplayName = "Roaming Aggressiveness"
        FixValue = "1. Lowest"
        DefaultValue = "3. Medium"
    },
    @{
        Name = "TransmitPower"
        DisplayName = "Transmit Power"
        FixValue = "3. Medium"
        DefaultValue = "5. Highest"
    }
)

function Write-Status {
    param(
        [string]$Message,
        [ValidateSet("Info", "Success", "Warning", "Error")]
        [string]$Type = "Info"
    )

    $colors = @{
        Info = "Cyan"
        Success = "Green"
        Warning = "Yellow"
        Error = "Red"
    }

    $prefix = @{
        Info = "[*]"
        Success = "[+]"
        Warning = "[!]"
        Error = "[-]"
    }

    Write-Host "$($prefix[$Type]) $Message" -ForegroundColor $colors[$Type]
}

function Get-WiFiAdapter {
    param([string]$Name)

    if ($Name) {
        $adapter = Get-NetAdapter -Name $Name -ErrorAction SilentlyContinue
    } else {
        $adapter = Get-NetAdapter | Where-Object {
            $_.InterfaceDescription -like "*Wi-Fi*" -or
            $_.InterfaceDescription -like "*Wireless*" -and
            $_.InterfaceDescription -notlike "*Virtual*" -and
            $_.InterfaceDescription -notlike "*Direct*"
        } | Select-Object -First 1
    }

    return $adapter
}

function Set-WiFiAdapterProperty {
    param(
        [string]$AdapterName,
        [string]$DisplayName,
        [string]$Value
    )

    try {
        $current = Get-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $DisplayName -ErrorAction SilentlyContinue

        if (-not $current) {
            Write-Status "Property '$DisplayName' not found on adapter" -Type Warning
            return $false
        }

        if ($current.DisplayValue -eq $Value) {
            Write-Status "$DisplayName already set to: $Value" -Type Info
            return $true
        }

        if ($PSCmdlet.ShouldProcess($AdapterName, "Set $DisplayName to $Value")) {
            Set-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $DisplayName -DisplayValue $Value
            Write-Status "$DisplayName changed: $($current.DisplayValue) -> $Value" -Type Success
        }
        return $true
    }
    catch {
        Write-Status "Failed to set $DisplayName : $_" -Type Error
        return $false
    }
}

function Set-UsbSelectiveSuspend {
    param(
        [bool]$Enabled
    )

    $value = if ($Enabled) { 1 } else { 0 }
    $state = if ($Enabled) { "Enabled" } else { "Disabled" }

    # USB selective suspend GUIDs
    $subgroupGuid = "2a737441-1930-4402-8d77-b2bebba308a3"
    $settingGuid = "48e6b7a6-50f5-4782-a5d4-53bb8f07e226"

    try {
        if ($PSCmdlet.ShouldProcess("Power Settings", "Set USB Selective Suspend to $state")) {
            # Set for AC power
            $null = powercfg /setacvalueindex SCHEME_CURRENT $subgroupGuid $settingGuid $value
            # Set for DC power (battery)
            $null = powercfg /setdcvalueindex SCHEME_CURRENT $subgroupGuid $settingGuid $value
            # Apply changes
            $null = powercfg /setactive SCHEME_CURRENT

            Write-Status "USB Selective Suspend set to: $state (AC and DC)" -Type Success
        }
        return $true
    }
    catch {
        Write-Status "Failed to set USB Selective Suspend: $_" -Type Error
        return $false
    }
}

function Get-CurrentSettings {
    param([string]$AdapterName)

    Write-Host "`n=== Current Settings ===" -ForegroundColor Cyan

    foreach ($setting in $Settings) {
        $prop = Get-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $setting.DisplayName -ErrorAction SilentlyContinue
        if ($prop) {
            $status = if ($prop.DisplayValue -eq $setting.FixValue) { "(Optimized)" } else { "(Default)" }
            Write-Host "  $($setting.DisplayName): $($prop.DisplayValue) $status"
        }
    }

    # Check USB selective suspend
    $usbSetting = powercfg /query SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 2>$null
    $usbSettingText = $usbSetting | Out-String
    if ($usbSettingText -match "Current AC Power Setting Index:\s+0x([0-9a-fA-F]+)") {
        $acValue = [int]("0x" + $Matches[1])
        $status = if ($acValue -eq 0) { "(Optimized)" } else { "(Default)" }
        Write-Host "  USB Selective Suspend: $(if ($acValue -eq 0) { 'Disabled' } else { 'Enabled' }) $status"
    }

    Write-Host ""
}

# Main execution
Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "  Bluetooth Coexistence Fix for Intel    " -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

# Find WiFi adapter
$wifiAdapter = Get-WiFiAdapter -Name $WiFiAdapterName

if (-not $wifiAdapter) {
    Write-Status "No WiFi adapter found. Please specify adapter name with -WiFiAdapterName" -Type Error
    exit 1
}

Write-Status "Found WiFi adapter: $($wifiAdapter.Name) ($($wifiAdapter.InterfaceDescription))" -Type Info

# Show current settings
Get-CurrentSettings -AdapterName $wifiAdapter.Name

# Determine USB suspend target
$usbSuspendTarget = $Revert

# Apply or preview changes
$action = if ($Revert) { "Reverting" } else { "Applying" }
Write-Host "=== $action Changes ===" -ForegroundColor Cyan

$success = $true

foreach ($setting in $Settings) {
    $targetValue = if ($Revert) { $setting.DefaultValue } else { $setting.FixValue }
    if (-not (Set-WiFiAdapterProperty -AdapterName $wifiAdapter.Name -DisplayName $setting.DisplayName -Value $targetValue)) {
        $success = $false
    }
}

if (-not (Set-UsbSelectiveSuspend -Enabled $usbSuspendTarget)) {
    $success = $false
}

# Summary
Write-Host ""
if ($WhatIfPreference) {
    Write-Status "WhatIf mode - no changes were made" -Type Info
} elseif ($success) {
    Write-Status "All changes applied successfully!" -Type Success
    Write-Host ""
    Write-Host "MANUAL STEP REQUIRED:" -ForegroundColor Yellow
    Write-Host "  1. Open Device Manager (devmgmt.msc)" -ForegroundColor Yellow
    Write-Host "  2. Expand 'Bluetooth'" -ForegroundColor Yellow
    Write-Host "  3. Right-click 'Intel(R) Wireless Bluetooth(R)' -> Properties" -ForegroundColor Yellow
    Write-Host "  4. Go to 'Power Management' tab" -ForegroundColor Yellow
    Write-Host "  5. Uncheck 'Allow the computer to turn off this device to save power'" -ForegroundColor Yellow
    Write-Host "  6. Click OK" -ForegroundColor Yellow
    Write-Host ""
    Write-Status "A reboot is recommended to ensure all changes take effect." -Type Info
} else {
    Write-Status "Some changes failed. Check errors above." -Type Warning
}

Write-Host ""
