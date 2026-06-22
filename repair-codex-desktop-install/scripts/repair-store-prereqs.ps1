[CmdletBinding()]
param(
    [string]$WorkDirectory = (Join-Path $env:ProgramData 'CodexDesktopInstallRepair'),
    [switch]$InstallAppInstallerDependencies,
    [switch]$InstallOrUpdateAppInstaller,
    [switch]$RepairUpdateServiceLocks,
    [switch]$StartStoreServices,
    [switch]$ResetStoreCache,
    [switch]$RunAll,
    [switch]$ForceSystemTask
)

$ErrorActionPreference = 'Stop'

if ($RunAll) {
    $InstallAppInstallerDependencies = $true
    $InstallOrUpdateAppInstaller = $true
    $RepairUpdateServiceLocks = $true
    $StartStoreServices = $true
    $ResetStoreCache = $true
}

if (-not ($InstallAppInstallerDependencies -or $InstallOrUpdateAppInstaller -or $RepairUpdateServiceLocks -or $StartStoreServices -or $ResetStoreCache)) {
    throw 'Choose at least one action: -StartStoreServices, -InstallAppInstallerDependencies, -InstallOrUpdateAppInstaller, -RepairUpdateServiceLocks, -ResetStoreCache, or -RunAll.'
}

function Test-Admin {
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    throw 'This repair script must run from an elevated PowerShell session.'
}

New-Item -ItemType Directory -Force -Path $WorkDirectory | Out-Null
$logPath = Join-Path $WorkDirectory 'repair-store-prereqs.log'

function Write-Log {
    param([string]$Message)
    $line = '{0:u} {1}' -f (Get-Date), $Message
    Add-Content -LiteralPath $logPath -Value $line
    Write-Host $Message
}

function Invoke-Download {
    param(
        [string]$Uri,
        [string]$OutFile
    )
    Write-Log "Downloading $Uri"
    Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
}

function Get-NativeArchitectureToken {
    $arch = $env:PROCESSOR_ARCHITECTURE
    if ($arch -eq 'ARM64') {
        return 'arm64'
    }
    if ([Environment]::Is64BitOperatingSystem) {
        return 'x64'
    }
    return 'x86'
}

function Install-AppInstallerDependencies {
    $depsZip = Join-Path $WorkDirectory 'DesktopAppInstaller_Dependencies.zip'
    $depsDir = Join-Path $WorkDirectory 'DesktopAppInstaller_Dependencies'

    Invoke-Download -Uri 'https://github.com/microsoft/winget-cli/releases/latest/download/DesktopAppInstaller_Dependencies.zip' -OutFile $depsZip
    if (Test-Path -LiteralPath $depsDir) {
        Remove-Item -LiteralPath $depsDir -Recurse -Force
    }
    Expand-Archive -LiteralPath $depsZip -DestinationPath $depsDir -Force

    $arch = Get-NativeArchitectureToken
    $packages = Get-ChildItem -LiteralPath $depsDir -Recurse -File |
        Where-Object {
            $_.Extension -in '.appx','.msix','.appxbundle','.msixbundle' -and
            ($_.Name -match $arch -or $_.Name -match 'neutral')
        } |
        Sort-Object FullName

    foreach ($package in $packages) {
        Write-Log "Installing dependency $($package.FullName)"
        try {
            Add-AppxPackage -Path $package.FullName -ErrorAction Stop
        } catch {
            Write-Log "Dependency install failed or already satisfied: $($_.Exception.Message)"
        }
    }
}

function Install-AppInstaller {
    $installer = Join-Path $WorkDirectory 'Microsoft.DesktopAppInstaller.msixbundle'
    Invoke-Download -Uri 'https://aka.ms/getwinget' -OutFile $installer
    Write-Log "Installing App Installer from $installer"
    Add-AppxPackage -Path $installer -ErrorAction Stop
}

function Start-StoreServices {
    foreach ($svc in 'wuauserv','DoSvc','WaaSMedicSvc','BITS','InstallService','ClipSVC','AppXSvc','TokenBroker','wlidsvc') {
        try {
            Write-Log "Setting $svc to demand start"
            & sc.exe config $svc start= demand | ForEach-Object { Write-Log "  $_" }
        } catch {
            Write-Log "sc config $svc failed: $($_.Exception.Message)"
        }

        try {
            Write-Log "Starting $svc"
            Start-Service -Name $svc -ErrorAction Stop
        } catch {
            Write-Log "Start-Service $svc failed: $($_.Exception.Message)"
        }
    }
}

function New-ServiceRepairScript {
    param([string]$Path)

    $content = @'
$ErrorActionPreference = 'Stop'
$logDir = Join-Path $env:ProgramData 'CodexDesktopInstallRepair'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logPath = Join-Path $logDir 'repair-update-services-system.log'

function Write-Log {
    param([string]$Message)
    Add-Content -LiteralPath $logPath -Value ('{0:u} {1}' -f (Get-Date), $Message)
}

trap {
    try {
        Add-Content -LiteralPath $logPath -Value ('{0:u} ERROR {1}' -f (Get-Date), $_.Exception.ToString())
    } catch {
    }
    exit 1
}

Write-Log ("Identity: {0}" -f ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name))

$baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey(
    [Microsoft.Win32.RegistryHive]::LocalMachine,
    [Microsoft.Win32.RegistryView]::Registry64
)

$inherit = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit
$prop = [System.Security.AccessControl.PropagationFlags]::None
$allow = [System.Security.AccessControl.AccessControlType]::Allow
$full = [System.Security.AccessControl.RegistryRights]::FullControl
$read = [System.Security.AccessControl.RegistryRights]::ReadKey

$rules = @(
    @{ Sid = 'S-1-5-18'; Rights = $full },
    @{ Sid = 'S-1-5-32-544'; Rights = $full },
    @{ Sid = 'S-1-3-0'; Rights = $full },
    @{ Sid = 'S-1-5-32-545'; Rights = $read },
    @{ Sid = 'S-1-15-2-1'; Rights = $read }
)

function Repair-ServiceKey {
    param(
        [string]$Name,
        [int]$StartValue
    )

    $subKey = "SYSTEM\CurrentControlSet\Services\$Name"
    Write-Log "Repairing $Name"

    $changeRights =
        [System.Security.AccessControl.RegistryRights]::ChangePermissions -bor
        [System.Security.AccessControl.RegistryRights]::ReadPermissions
    $key = $baseKey.OpenSubKey(
        $subKey,
        [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree,
        $changeRights
    )
    if ($null -eq $key) {
        throw "Failed to open $Name for ChangePermissions"
    }

    $acl = $key.GetAccessControl([System.Security.AccessControl.AccessControlSections]::Access)
    $acl.SetAccessRuleProtection($false, $true)
    foreach ($entry in $rules) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($entry.Sid)
        $rule = New-Object System.Security.AccessControl.RegistryAccessRule(
            $sid,
            $entry.Rights,
            $inherit,
            $prop,
            $allow
        )
        $acl.SetAccessRule($rule)
    }
    $key.SetAccessControl($acl)
    $key.Close()

    $valueRights =
        [System.Security.AccessControl.RegistryRights]::SetValue -bor
        [System.Security.AccessControl.RegistryRights]::ReadKey
    $valueKey = $baseKey.OpenSubKey(
        $subKey,
        [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree,
        $valueRights
    )
    if ($null -eq $valueKey) {
        throw "Failed to open $Name for SetValue after ACL repair"
    }
    $valueKey.SetValue('Start', $StartValue, [Microsoft.Win32.RegistryValueKind]::DWord)
    $valueKey.DeleteValue('WubLock', $false)
    $valueKey.Close()

    Write-Log "Finished $Name"
}

Repair-ServiceKey -Name 'wuauserv' -StartValue 3
Repair-ServiceKey -Name 'DoSvc' -StartValue 3
Repair-ServiceKey -Name 'WaaSMedicSvc' -StartValue 3

$baseKey.Close()

foreach ($svc in 'wuauserv','DoSvc','WaaSMedicSvc') {
    try {
        Start-Service -Name $svc -ErrorAction Stop
        Write-Log "Started $svc"
    } catch {
        Write-Log ("Start-Service {0} failed: {1}" -f $svc, $_.Exception.Message)
    }
}

Write-Log 'Completed update service registry repair'
'@

    Set-Content -LiteralPath $Path -Value $content -Encoding UTF8
}

function Invoke-ServiceLockRepair {
    $scriptPath = Join-Path $WorkDirectory 'repair-update-services-system.ps1'
    New-ServiceRepairScript -Path $scriptPath

    if (-not $ForceSystemTask) {
        try {
            Write-Log 'Attempting service registry repair in the current elevated session'
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath
            Write-Log 'Current-session service registry repair completed'
            return
        } catch {
            Write-Log "Current-session repair failed: $($_.Exception.Message)"
            Write-Log 'Falling back to a one-shot SYSTEM scheduled task'
        }
    }

    $taskName = 'CodexRepairUpdateServicesOnce'
    $taskTime = (Get-Date).AddMinutes(2).ToString('HH:mm')
    $taskCommand = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""

    & schtasks.exe /Create /TN $taskName /SC ONCE /ST $taskTime /TR $taskCommand /RU SYSTEM /RL HIGHEST /F | ForEach-Object { Write-Log "  $_" }
    & schtasks.exe /Run /TN $taskName | ForEach-Object { Write-Log "  $_" }
    Start-Sleep -Seconds 8
    & schtasks.exe /Query /TN $taskName /V /FO LIST | ForEach-Object { Write-Log "  $_" }
    & schtasks.exe /Delete /TN $taskName /F | ForEach-Object { Write-Log "  $_" }
}

Write-Log 'Starting Codex Desktop Store prerequisite repair'

if ($InstallAppInstallerDependencies) {
    Install-AppInstallerDependencies
}

if ($InstallOrUpdateAppInstaller) {
    Install-AppInstaller
}

if ($RepairUpdateServiceLocks) {
    Invoke-ServiceLockRepair
}

if ($StartStoreServices) {
    Start-StoreServices
}

if ($ResetStoreCache) {
    Write-Log 'Running wsreset.exe'
    Start-Process -FilePath wsreset.exe -Wait
}

Write-Log 'Repair script completed'
Write-Host "Log: $logPath"
