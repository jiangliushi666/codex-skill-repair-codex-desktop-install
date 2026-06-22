param(
    [string]$OutputDirectory = (Join-Path $env:TEMP 'codex-desktop-install-diagnostics')
)

$ErrorActionPreference = 'Continue'

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$summaryPath = Join-Path $OutputDirectory 'summary.txt'
$eventsPath = Join-Path $OutputDirectory 'events.txt'

function Add-Line {
    param([string]$Value = '')
    Add-Content -LiteralPath $summaryPath -Value $Value
}

function Test-Admin {
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-RegistryValueSafe {
    param(
        [string]$Path,
        [string]$Name
    )
    try {
        $item = Get-ItemProperty -LiteralPath $Path -ErrorAction Stop
        return $item.$Name
    } catch {
        return $null
    }
}

function Get-WingetCommand {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'),
        (Join-Path $env:ProgramFiles 'WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe')
    )

    foreach ($candidate in $candidates) {
        $matches = Get-Item -Path $candidate -ErrorAction SilentlyContinue
        if ($matches) {
            return ($matches | Select-Object -First 1).FullName
        }
    }

    return $null
}

Remove-Item -LiteralPath $summaryPath -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $eventsPath -ErrorAction SilentlyContinue

Add-Line 'Codex Desktop install diagnostics'
Add-Line ('Generated: {0:u}' -f (Get-Date))
Add-Line ('Computer: {0}' -f $env:COMPUTERNAME)
Add-Line ('User: {0}' -f ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name))
Add-Line ('Administrator: {0}' -f (Test-Admin))
Add-Line ''

Add-Line 'Operating system'
try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    Add-Line ('Caption: {0}' -f $os.Caption)
    Add-Line ('Version: {0}' -f $os.Version)
    Add-Line ('Build: {0}' -f $os.BuildNumber)
    Add-Line ('Architecture: {0}' -f $os.OSArchitecture)
} catch {
    Add-Line ('OS query failed: {0}' -f $_.Exception.Message)
}
Add-Line ''

Add-Line 'App packages'
foreach ($packageName in 'OpenAI.Codex','Microsoft.DesktopAppInstaller','Microsoft.WindowsStore','Microsoft.StorePurchaseApp','Microsoft.VCLibs.140.00') {
    try {
        $packages = Get-AppxPackage -Name $packageName -AllUsers -ErrorAction Stop
        if ($packages) {
            foreach ($package in $packages) {
                Add-Line ('{0}: {1} {2}' -f $packageName, $package.Version, $package.PackageFullName)
            }
        } else {
            Add-Line ('{0}: not installed' -f $packageName)
        }
    } catch {
        Add-Line ('{0}: query failed: {1}' -f $packageName, $_.Exception.Message)
    }
}
Add-Line ''

Add-Line 'winget'
$winget = Get-WingetCommand
if ($winget) {
    Add-Line ('Path: {0}' -f $winget)
    try {
        Add-Line ('Version: {0}' -f (& $winget --version))
    } catch {
        Add-Line ('Version query failed: {0}' -f $_.Exception.Message)
    }
    try {
        Add-Line 'Sources:'
        (& $winget source list --accept-source-agreements 2>&1) | ForEach-Object { Add-Line ('  {0}' -f $_) }
    } catch {
        Add-Line ('Source query failed: {0}' -f $_.Exception.Message)
    }
} else {
    Add-Line 'winget.exe not found'
}
Add-Line ''

Add-Line 'Services'
$serviceNames = 'wuauserv','DoSvc','WaaSMedicSvc','BITS','InstallService','ClipSVC','AppXSvc','TokenBroker','wlidsvc'
foreach ($name in $serviceNames) {
    try {
        $svc = Get-Service -Name $name -ErrorAction Stop
        $cim = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction SilentlyContinue
        $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$name"
        $startValue = Get-RegistryValueSafe -Path $regPath -Name 'Start'
        $wubLock = Get-RegistryValueSafe -Path $regPath -Name 'WubLock'
        Add-Line ('{0}: status={1}; startType={2}; cimStart={3}; regStart={4}; WubLock={5}' -f $name, $svc.Status, $svc.StartType, $cim.StartMode, $startValue, $wubLock)
        try {
            $acl = Get-Acl -LiteralPath $regPath -ErrorAction Stop
            Add-Line ('  owner={0}; protected={1}' -f $acl.Owner, $acl.AreAccessRulesProtected)
        } catch {
            Add-Line ('  acl query failed: {0}' -f $_.Exception.Message)
        }
    } catch {
        Add-Line ('{0}: service query failed: {1}' -f $name, $_.Exception.Message)
    }
}
Add-Line ''

Add-Line 'Recent relevant events'
$eventSpecs = @(
    @{ LogName = 'Microsoft-Windows-AppXDeploymentServer/Operational'; Count = 25 },
    @{ LogName = 'Microsoft-Windows-AppXDeployment/Operational'; Count = 25 },
    @{ LogName = 'Microsoft-Windows-Store/Operational'; Count = 25 },
    @{ LogName = 'System'; ProviderName = 'Service Control Manager'; Count = 25 }
)

foreach ($spec in $eventSpecs) {
    Add-Content -LiteralPath $eventsPath -Value ("==== {0} ====" -f $spec.LogName)
    try {
        $filter = @{ LogName = $spec.LogName }
        if ($spec.ProviderName) {
            $filter.ProviderName = $spec.ProviderName
        }
        Get-WinEvent -FilterHashtable $filter -MaxEvents $spec.Count -ErrorAction Stop |
            Select-Object TimeCreated, Id, ProviderName, LevelDisplayName, Message |
            Format-List |
            Out-String -Width 240 |
            Add-Content -LiteralPath $eventsPath
        Add-Line ('Event log captured: {0}' -f $spec.LogName)
    } catch {
        Add-Content -LiteralPath $eventsPath -Value ('Failed: {0}' -f $_.Exception.Message)
        Add-Line ('Event log failed: {0}: {1}' -f $spec.LogName, $_.Exception.Message)
    }
}

Add-Line ''
Add-Line ('Summary: {0}' -f $summaryPath)
Add-Line ('Events: {0}' -f $eventsPath)

Write-Host "Diagnostics written to: $OutputDirectory"
Write-Host "Summary: $summaryPath"
Write-Host "Events: $eventsPath"
