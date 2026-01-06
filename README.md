# Bluetooth Coexistence Fix for Intel Combo WiFi/BT Adapters

Fix for trackpad stutter and input lag when using Bluetooth peripherals alongside Bluetooth audio on Windows systems with Intel combo WiFi/Bluetooth adapters.

## Problem Description

When using a Bluetooth input device (such as Apple Magic Trackpad 2, Magic Mouse, or other Bluetooth HID devices) simultaneously with Bluetooth audio streaming (headphones, speakers), users experience:

- Trackpad/mouse cursor stuttering
- Input lag and dropped inputs
- Jerky pointer movement
- Intermittent connection issues

This is caused by **2.4GHz band congestion** - both Bluetooth and 2.4GHz WiFi operate on the same frequency band, and Intel combo adapters can struggle with simultaneous high-bandwidth Bluetooth audio (A2DP) and HID input.

## Affected Hardware

- **WiFi/BT Adapter:** Intel AX200, AX201, AX210, AX211, and similar combo adapters
- **OS:** Windows 10/11
- **Bluetooth Devices:** Any combination of:
  - Input: Apple Magic Trackpad, Magic Mouse, Logitech MX series, etc.
  - Audio: AirPods, Sony WH-1000XM series, Surface Headphones, JBL speakers, etc.

## Solution Overview

This fix optimizes Windows and Intel adapter settings to reduce 2.4GHz interference:

| Setting | Before | After | Impact |
|---------|--------|-------|--------|
| Preferred Band | No Preference | 5GHz Preferred | Moves WiFi off 2.4GHz |
| Roaming Aggressiveness | Medium | Lowest | Reduces WiFi scanning |
| USB Selective Suspend | Enabled | Disabled | Prevents BT adapter sleep |
| Transmit Power | Highest | Medium | Reduces 2.4GHz interference |

## Quick Start

### Option 1: Automated Fix (Recommended)

Run PowerShell as Administrator:

```powershell
.\Fix-BluetoothCoexistence.ps1
```

> **Note:** After running the script, you must manually disable Bluetooth adapter power management:
> 1. Open Device Manager (`devmgmt.msc`)
> 2. Expand **Bluetooth** → Right-click **Intel(R) Wireless Bluetooth(R)** → Properties
> 3. **Power Management** tab → Uncheck "Allow the computer to turn off this device to save power"
> 4. Click OK
>
> This step cannot be automated and is required for the fix to be fully effective.

### Option 2: Manual Steps

1. **Set WiFi to prefer 5GHz band:**
   - Open Device Manager → Network Adapters
   - Right-click Intel WiFi adapter → Properties → Advanced
   - Set "Preferred Band" to "Prefer 5GHz band"

2. **Reduce Roaming Aggressiveness:**
   - Same location, set "Roaming Aggressiveness" to "Lowest"

3. **Disable USB Selective Suspend:**
   - Open Power Options → Change plan settings → Change advanced power settings
   - USB settings → USB selective suspend setting → Disabled

4. **Disable Bluetooth adapter power management:**
   - Device Manager → Bluetooth → Intel Wireless Bluetooth
   - Properties → Power Management
   - Uncheck "Allow the computer to turn off this device to save power"

## Scripts

### Fix-BluetoothCoexistence.ps1

Applies all fixes automatically. Requires Administrator privileges.

```powershell
# Run with default settings
.\Fix-BluetoothCoexistence.ps1

# Preview changes without applying
.\Fix-BluetoothCoexistence.ps1 -WhatIf

# Revert to default settings
.\Fix-BluetoothCoexistence.ps1 -Revert
```

#### What the script does

The script applies the following changes to your system:

**1. WiFi Adapter Settings** (via `Set-NetAdapterAdvancedProperty`)

| Property | Value | Command |
|----------|-------|---------|
| Preferred Band | `3. Prefer 5GHz band` | `Set-NetAdapterAdvancedProperty -Name "Wi-Fi" -DisplayName "Preferred Band" -DisplayValue "3. Prefer 5GHz band"` |
| Roaming Aggressiveness | `1. Lowest` | `Set-NetAdapterAdvancedProperty -Name "Wi-Fi" -DisplayName "Roaming Aggressiveness" -DisplayValue "1. Lowest"` |
| Transmit Power | `3. Medium` | `Set-NetAdapterAdvancedProperty -Name "Wi-Fi" -DisplayName "Transmit Power" -DisplayValue "3. Medium"` |

**2. USB Selective Suspend** (via `powercfg`)

Disables USB selective suspend for both AC (plugged in) and DC (battery) power modes:

```powershell
# Disable for AC power
powercfg /setacvalueindex SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0

# Disable for DC power (battery)
powercfg /setdcvalueindex SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0

# Apply changes to active power scheme
powercfg /setactive SCHEME_CURRENT
```

The GUIDs used:
- `2a737441-1930-4402-8d77-b2bebba308a3` = USB settings subgroup
- `48e6b7a6-50f5-4782-a5d4-53bb8f07e226` = USB selective suspend setting

**3. Manual Step Required**

The script cannot modify Device Manager power management settings programmatically. You must manually:

1. Open Device Manager (`devmgmt.msc`)
2. Expand **Bluetooth**
3. Right-click **Intel(R) Wireless Bluetooth(R)** → Properties
4. Go to **Power Management** tab
5. Uncheck **"Allow the computer to turn off this device to save power"**
6. Click OK

#### Revert behavior

When run with `-Revert`, the script restores Windows defaults:

| Property | Default Value |
|----------|---------------|
| Preferred Band | `1. No Preference` |
| Roaming Aggressiveness | `3. Medium` |
| Transmit Power | `5. Highest` |
| USB Selective Suspend | Enabled (1) |

### Diagnose-BluetoothCoexistence.ps1

Diagnoses current system configuration and identifies potential issues.

```powershell
.\Diagnose-BluetoothCoexistence.ps1

# Save diagnostics to JSON file
.\Diagnose-BluetoothCoexistence.ps1 -OutputFile "diagnostics.json"
```

#### What the diagnostic script checks

- **System**: Windows version and build number
- **WiFi Adapter**: Model, driver version, connection status
- **WiFi Settings**: Preferred band, roaming aggressiveness, transmit power
- **Current WiFi Band**: Whether connected on 2.4GHz or 5GHz
- **Bluetooth Adapter**: Model, driver version, status
- **Connected Devices**: Lists all paired Bluetooth devices with type detection (Audio/HID)
- **Power Settings**: USB selective suspend state, active power scheme

The script outputs a summary with `[OK]`, `[!!]` (warning), or `[XX]` (error) indicators for each setting.

## Additional Recommendations

### If issues persist:

1. **Update drivers** - Get latest Intel WiFi/BT drivers from [Intel Download Center](https://www.intel.com/content/www/us/en/download-center/home.html)

2. **Use 5GHz WiFi network** - Connect to a 5GHz-only SSID if available

3. **Consider USB Bluetooth dongle** - A dedicated Bluetooth 5.0+ USB adapter bypasses the combo chip entirely:
   - TP-Link UB500
   - ASUS USB-BT500
   - Any CSR8510/RTL8761B based adapter

4. **Reduce audio codec quality** - Some devices support switching from AAC/aptX to SBC, reducing bandwidth

## Technical Background

### Why does this happen?

Intel combo adapters share a single radio for both WiFi and Bluetooth on the 2.4GHz band. The adapter uses **time-division multiplexing** to switch between WiFi and Bluetooth, but this can fail under heavy load:

```
2.4GHz Band Usage:
├── WiFi 2.4GHz:     Channels 1-14 (2.400-2.484 GHz)
├── Bluetooth:       79 channels (2.402-2.480 GHz)
└── Overlap:         Nearly complete overlap!

5GHz Band Usage:
├── WiFi 5GHz:       Channels 36-165 (5.170-5.835 GHz)
├── Bluetooth:       Not used
└── Overlap:         None - Bluetooth stays on 2.4GHz
```

By forcing WiFi to 5GHz, Bluetooth gets exclusive access to the 2.4GHz radio time slots.

### Why USB Selective Suspend matters

Windows can suspend USB devices to save power. For Bluetooth adapters, this adds latency when waking from suspend and can cause connection instability during the wake cycle.

## Compatibility

| Windows Version | Supported |
|-----------------|-----------|
| Windows 11 24H2 | Yes |
| Windows 11 23H2 | Yes |
| Windows 11 22H2 | Yes |
| Windows 10 22H2 | Yes |
| Windows 10 21H2 | Yes |

| Intel Adapter | Tested |
|---------------|--------|
| AX201 | Yes |
| AX200 | Community reported |
| AX210 | Community reported |
| AX211 | Community reported |
| AC 9560 | Community reported |
| AC 9260 | Community reported |

## Troubleshooting

### Script fails with "Access Denied"
Run PowerShell as Administrator.

### WiFi adapter not found
The script looks for adapters matching `*Wi-Fi*` or `*Wireless*`. Check your adapter name:
```powershell
Get-NetAdapter | Select-Object Name, InterfaceDescription
```

### Changes don't persist after reboot
Run the fix script again, or apply settings manually through Device Manager (these persist).

### 5GHz network not available
Your router may not broadcast 5GHz, or you're out of range. 5GHz has shorter range than 2.4GHz.

## Contributing

Contributions welcome! Please test on your hardware and report results.

## License

MIT License - See [LICENSE](LICENSE) file.

## Acknowledgments

- [Intel WiFi/Bluetooth Coexistence Documentation](https://www.intel.com/content/www/us/en/support/articles/000059418/wireless.html)
- Windows hardware community for testing and feedback
