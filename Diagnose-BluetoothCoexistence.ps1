<#
.SYNOPSIS
    Diagnoses Bluetooth coexistence issues on Intel combo WiFi/Bluetooth adapters.

.DESCRIPTION
    This script collects system information relevant to Bluetooth/WiFi coexistence
    issues and identifies potential problems with current configuration.

.PARAMETER OutputFile
    Optional path to save diagnostic output as JSON.

.EXAMPLE
    .\Diagnose-BluetoothCoexistence.ps1
    Runs diagnostics and displays results.

.EXAMPLE
    .\Diagnose-BluetoothCoexistence.ps1 -OutputFile "diagnostics.json"
    Runs diagnostics and saves results to JSON file.

.NOTES
    Author: Community
    Version: 1.0.0
#>

[CmdletBinding()]
param(
    [string]$OutputFile
)

$ErrorActionPreference = "Continue"

function Write-Section {
    param([string]$Title)
    Write-Host "`n=== $Title ===" -ForegroundColor Cyan
}

function Write-Finding {
    param(
        [string]$Name,
        [string]$Value,
        [ValidateSet("Good", "Warning", "Bad", "Info")]
        [string]$Status = "Info"
    )

    $colors = @{
        Good = "Green"
        Warning = "Yellow"
        Bad = "Red"
        Info = "White"
    }

    $indicators = @{
        Good = "[OK]"
        Warning = "[!!]"
        Bad = "[XX]"
        Info = "[--]"
    }

    Write-Host "  $($indicators[$Status]) " -ForegroundColor $colors[$Status] -NoNewline
    Write-Host "${Name}: " -NoNewline
    Write-Host $Value -ForegroundColor $colors[$Status]
}

$diagnostics = @{
    Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    System = @{}
    WiFi = @{}
    Bluetooth = @{}
    PowerSettings = @{}
    Issues = @()
    Recommendations = @()
}

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  Bluetooth Coexistence Diagnostics        " -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

# System Info
Write-Section "System Information"

$os = Get-CimInstance Win32_OperatingSystem
$diagnostics.System.OS = "$($os.Caption) $($os.Version)"
$diagnostics.System.Build = $os.BuildNumber
Write-Finding -Name "Operating System" -Value $diagnostics.System.OS -Status Info

# WiFi Adapter
Write-Section "WiFi Adapter"

$wifiAdapter = Get-NetAdapter | Where-Object {
    $_.InterfaceDescription -like "*Wi-Fi*" -or
    $_.InterfaceDescription -like "*Wireless*" -and
    $_.InterfaceDescription -notlike "*Virtual*"
} | Select-Object -First 1

if ($wifiAdapter) {
    $diagnostics.WiFi.Name = $wifiAdapter.Name
    $diagnostics.WiFi.Description = $wifiAdapter.InterfaceDescription
    $diagnostics.WiFi.Status = $wifiAdapter.Status
    $diagnostics.WiFi.DriverVersion = $wifiAdapter.DriverVersion

    Write-Finding -Name "Adapter" -Value $wifiAdapter.InterfaceDescription -Status Info
    Write-Finding -Name "Driver Version" -Value $wifiAdapter.DriverVersion -Status Info
    Write-Finding -Name "Status" -Value $wifiAdapter.Status -Status $(if ($wifiAdapter.Status -eq "Up") { "Good" } else { "Warning" })

    # Get advanced properties
    $props = Get-NetAdapterAdvancedProperty -Name $wifiAdapter.Name -ErrorAction SilentlyContinue

    # Preferred Band
    $prefBand = $props | Where-Object { $_.DisplayName -eq "Preferred Band" }
    if ($prefBand) {
        $diagnostics.WiFi.PreferredBand = $prefBand.DisplayValue
        $status = if ($prefBand.DisplayValue -like "*5GHz*") { "Good" } elseif ($prefBand.DisplayValue -like "*No Preference*") { "Warning" } else { "Bad" }
        Write-Finding -Name "Preferred Band" -Value $prefBand.DisplayValue -Status $status

        if ($status -ne "Good") {
            $diagnostics.Issues += "WiFi Preferred Band is not set to 5GHz"
            $diagnostics.Recommendations += "Set Preferred Band to '5GHz' to reduce 2.4GHz interference"
        }
    }

    # Roaming Aggressiveness
    $roaming = $props | Where-Object { $_.DisplayName -eq "Roaming Aggressiveness" }
    if ($roaming) {
        $diagnostics.WiFi.RoamingAggressiveness = $roaming.DisplayValue
        $status = if ($roaming.DisplayValue -like "*Lowest*") { "Good" } elseif ($roaming.DisplayValue -like "*Medium*") { "Warning" } else { "Bad" }
        Write-Finding -Name "Roaming Aggressiveness" -Value $roaming.DisplayValue -Status $status

        if ($status -ne "Good") {
            $diagnostics.Issues += "Roaming Aggressiveness is not set to Lowest"
            $diagnostics.Recommendations += "Set Roaming Aggressiveness to 'Lowest' to reduce WiFi scanning"
        }
    }

    # Transmit Power
    $txPower = $props | Where-Object { $_.DisplayName -eq "Transmit Power" }
    if ($txPower) {
        $diagnostics.WiFi.TransmitPower = $txPower.DisplayValue
        $status = if ($txPower.DisplayValue -like "*Highest*") { "Warning" } else { "Good" }
        Write-Finding -Name "Transmit Power" -Value $txPower.DisplayValue -Status $status
    }

    # Current connection
    $wlanInfo = netsh wlan show interfaces 2>$null
    if ($wlanInfo -match "Radio type\s+:\s+(.+)") {
        $radioType = $Matches[1].Trim()
        $diagnostics.WiFi.RadioType = $radioType
        $status = if ($radioType -like "*802.11a*" -or $radioType -like "*802.11ac*" -or $radioType -like "*802.11ax*") { "Good" } else { "Warning" }
        Write-Finding -Name "Current Radio Type" -Value $radioType -Status $status

        if ($radioType -like "*802.11n*" -or $radioType -like "*802.11g*" -or $radioType -like "*802.11b*") {
            $diagnostics.Issues += "Currently connected on 2.4GHz band ($radioType)"
            $diagnostics.Recommendations += "Connect to a 5GHz WiFi network if available"
        }
    } elseif ($wlanInfo -match "State\s+:\s+disconnected") {
        $diagnostics.WiFi.Connected = $false
        Write-Finding -Name "WiFi Connection" -Value "Disconnected" -Status Info
    }

} else {
    Write-Finding -Name "WiFi Adapter" -Value "Not found" -Status Bad
    $diagnostics.Issues += "No WiFi adapter found"
}

# Bluetooth
Write-Section "Bluetooth Adapter"

$btAdapter = Get-PnpDevice -Class Bluetooth | Where-Object { $_.Name -like "*Intel*Wireless*Bluetooth*" }

if ($btAdapter) {
    $diagnostics.Bluetooth.Name = $btAdapter.Name
    $diagnostics.Bluetooth.Status = $btAdapter.Status
    Write-Finding -Name "Adapter" -Value $btAdapter.Name -Status Info

    # Get driver info
    $btDriver = Get-WmiObject Win32_PnPSignedDriver | Where-Object { $_.DeviceName -eq $btAdapter.Name }
    if ($btDriver) {
        $diagnostics.Bluetooth.DriverVersion = $btDriver.DriverVersion
        Write-Finding -Name "Driver Version" -Value $btDriver.DriverVersion -Status Info
    }

    Write-Finding -Name "Status" -Value $btAdapter.Status -Status $(if ($btAdapter.Status -eq "OK") { "Good" } else { "Bad" })
} else {
    # Try to find any Bluetooth adapter
    $anyBt = Get-PnpDevice -Class Bluetooth | Where-Object { $_.Name -like "*Bluetooth*" -and $_.Status -eq "OK" } | Select-Object -First 1
    if ($anyBt) {
        $diagnostics.Bluetooth.Name = $anyBt.Name
        Write-Finding -Name "Adapter" -Value $anyBt.Name -Status Info
        Write-Finding -Name "Note" -Value "Non-Intel adapter detected" -Status Info
    } else {
        Write-Finding -Name "Bluetooth Adapter" -Value "Not found" -Status Bad
    }
}

# Connected Bluetooth devices
Write-Section "Connected Bluetooth Devices"

$btDevices = Get-PnpDevice -Class Bluetooth | Where-Object {
    $_.Status -eq "OK" -and
    $_.Name -notlike "*Enumerator*" -and
    $_.Name -notlike "*Intel*" -and
    $_.Name -notlike "*Microsoft*" -and
    $_.Name -notlike "*Service*" -and
    $_.Name -notlike "*RFCOMM*" -and
    $_.Name -notlike "*Generic*"
}

$diagnostics.Bluetooth.ConnectedDevices = @()

foreach ($device in $btDevices) {
    $deviceInfo = @{
        Name = $device.Name
        InstanceId = $device.InstanceId
    }

    # Detect device type
    $type = "Unknown"
    if ($device.Name -like "*Trackpad*" -or $device.Name -like "*Mouse*") {
        $type = "Input (HID)"
    } elseif ($device.Name -like "*AirPods*" -or $device.Name -like "*Headphones*" -or $device.Name -like "*WH-*" -or $device.Name -like "*Speaker*" -or $device.Name -like "*JBL*" -or $device.Name -like "*Xtreme*") {
        $type = "Audio (A2DP)"
    } elseif ($device.InstanceId -like "*Avrcp*") {
        $type = "Audio Control (AVRCP)"
        continue # Skip AVRCP transports in display
    }

    $deviceInfo.Type = $type
    $diagnostics.Bluetooth.ConnectedDevices += $deviceInfo

    Write-Finding -Name $device.Name -Value $type -Status Info
}

if ($diagnostics.Bluetooth.ConnectedDevices.Count -eq 0) {
    Write-Finding -Name "Devices" -Value "No active Bluetooth peripherals detected" -Status Info
}

# Power Settings
Write-Section "Power Settings"

# USB Selective Suspend
$usbSetting = powercfg /query SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 2>$null
$usbSettingText = $usbSetting | Out-String

if ($usbSettingText -match "Current AC Power Setting Index:\s+0x([0-9a-fA-F]+)") {
    $acValue = [int]("0x" + $Matches[1])
    $diagnostics.PowerSettings.UsbSelectiveSuspendAC = if ($acValue -eq 0) { "Disabled" } else { "Enabled" }
    $status = if ($acValue -eq 0) { "Good" } else { "Warning" }
    Write-Finding -Name "USB Selective Suspend (AC)" -Value $diagnostics.PowerSettings.UsbSelectiveSuspendAC -Status $status

    if ($acValue -ne 0) {
        $diagnostics.Issues += "USB Selective Suspend is enabled (AC)"
        $diagnostics.Recommendations += "Disable USB Selective Suspend to prevent Bluetooth adapter sleep"
    }
}

if ($usbSettingText -match "Current DC Power Setting Index:\s+0x([0-9a-fA-F]+)") {
    $dcValue = [int]("0x" + $Matches[1])
    $diagnostics.PowerSettings.UsbSelectiveSuspendDC = if ($dcValue -eq 0) { "Disabled" } else { "Enabled" }
    $status = if ($dcValue -eq 0) { "Good" } else { "Warning" }
    Write-Finding -Name "USB Selective Suspend (Battery)" -Value $diagnostics.PowerSettings.UsbSelectiveSuspendDC -Status $status
}

# Power scheme
$powerScheme = powercfg /getactivescheme
if ($powerScheme -match "Power Scheme GUID:\s+\S+\s+\((.+)\)") {
    $diagnostics.PowerSettings.ActiveScheme = $Matches[1]
    Write-Finding -Name "Active Power Scheme" -Value $Matches[1] -Status Info
}

# Summary
Write-Section "Summary"

if ($diagnostics.Issues.Count -eq 0) {
    Write-Host "  " -NoNewline
    Write-Host "No issues detected! Your system appears to be optimized." -ForegroundColor Green
} else {
    Write-Host "  Found $($diagnostics.Issues.Count) potential issue(s):" -ForegroundColor Yellow
    Write-Host ""
    foreach ($issue in $diagnostics.Issues) {
        Write-Host "  - $issue" -ForegroundColor Yellow
    }
}

if ($diagnostics.Recommendations.Count -gt 0) {
    Write-Host ""
    Write-Host "  Recommendations:" -ForegroundColor Cyan
    foreach ($rec in $diagnostics.Recommendations) {
        Write-Host "  > $rec" -ForegroundColor White
    }
    Write-Host ""
    Write-Host "  Run " -NoNewline
    Write-Host ".\Fix-BluetoothCoexistence.ps1" -ForegroundColor Green -NoNewline
    Write-Host " to apply recommended fixes."
}

# Export to JSON if requested
if ($OutputFile) {
    $diagnostics | ConvertTo-Json -Depth 5 | Out-File -FilePath $OutputFile -Encoding UTF8
    Write-Host ""
    Write-Finding -Name "Diagnostics saved to" -Value $OutputFile -Status Info
}

Write-Host ""
