# Troubleshooting Reference

## Error map

| Symptom | Likely cause | Preferred action |
| --- | --- | --- |
| Microsoft Store shows `0x00000194` for Codex | Store product page or entitlement lookup failed | Use `install-codex-official.ps1 -Run`; repair Store only if the user needs Store working |
| "Cannot open this app package" or XML parse failure after downloading Codex | The Microsoft download endpoint returned a signed executable but the file was saved as `.appinstaller` | Save the file as `.exe`, verify Authenticode signature, run it |
| `winget install --source msstore` hangs or logs account errors | Microsoft Store has no primary signed-in account or entitlement cannot be resolved | Sign into Microsoft Store, then retry; otherwise use the official installer |
| App Installer update fails because `Microsoft.VCLibs.140.00` is too old or missing | App Installer dependencies are missing | Run `repair-store-prereqs.ps1 -InstallAppInstallerDependencies -InstallOrUpdateAppInstaller` as Administrator |
| Store/App Installer cannot start Windows Update capabilities | `wuauserv`, `DoSvc`, or `WaaSMedicSvc` is disabled or locked | Run diagnostics, then `repair-store-prereqs.ps1 -RepairUpdateServiceLocks -StartStoreServices` as Administrator |
| Service registry keys include `WubLock=1` | A Windows Update blocker tool locked update services | Remove `WubLock` and restore normal service ACL/start values with the repair script |
| `install-codex-official.ps1 -Run` looks hung; `Get-DeliveryOptimizationStatus` reports jobs stuck in `Paused` | The installer opened a Microsoft Store download dialog that is waiting for a manual click. The download has not started yet | Click the download button in the "Microsoft Store" dialog. Do **not** kill the installer — see "Interactive Store download dialog" below |
| Microsoft Store never attempts an update; `AppXDeploymentServer/Operational` has no entries for the package | `HKLM\SOFTWARE\Policies\Microsoft\WindowsStore\AutoDownload = 2` disables Store auto-updates (commonly set by third-party "optimizer" tools) | Set `AutoDownload` to `4`, then re-run the update. Verify `ClipSVC` is running — Store licensing fails silently when it is stopped |

## Interactive Store download dialog

`install-codex-official.ps1 -Run` is **not** fully unattended. Launching the verified
`Codex-StoreInstaller.exe` opens a small Microsoft Store window (~512x296, window title
`Microsoft Store`, owned by the `Codex-StoreInstaller` process) that shows the app name and a
download button. **Nothing downloads until that button is clicked.**

This matters because the waiting state is easy to misread as a network failure:

- `Get-DeliveryOptimizationStatus` shows jobs sitting in `Paused`
- Byte counters do not advance, sometimes for tens of minutes
- The installer process stays alive and consumes CPU, so it looks busy

`Paused` here means "awaiting user confirmation", not "stalled transfer". Killing and relaunching
the installer only reproduces the same wait.

When driving this headlessly (agent, remote session, or while the user is in a full-screen app),
read the dialog instead of guessing. Capture it with `PrintWindow` using
`PW_RENDERFULLCONTENT` (flag `2`) so it renders even when occluded:

```powershell
$p = Get-Process -Name 'Codex-StoreInstaller' |
     Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
# PrintWindow($p.MainWindowHandle, $hdc, 2) -> Bitmap.Save(...)
```

Or read its text without a screenshot via UI Automation:

```powershell
Add-Type -AssemblyName UIAutomationClient
$e = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
$e.FindAll([System.Windows.Automation.TreeScope]::Descendants,
           [System.Windows.Automation.Condition]::TrueCondition) |
  ForEach-Object { $_.Current.Name }
```

Once the button is clicked the dialog reports normal progress
(`正在下载... (16%)` / `已下载 114.9 MB (共 721.4 MB)`) and completes on its own.
The Codex/ChatGPT payload is roughly **721 MB**, so allow several minutes.


## Known package details

- Codex Microsoft Store product ID: `9PLM9XGG6VKS`
- Codex package family observed on Windows: `OpenAI.Codex_2p2nqsd0c76g0`
- Official Codex Windows installer endpoint observed from the ChatGPT download page: `https://get.microsoft.com/installer/download/9PLM9XGG6VKS?cid=website_cta_psi`
- Expected installer signer: Microsoft Corporation
- Expected installer description/product: Store Installer

## Repair order

1. Collect diagnostics.
2. Use the official installer when the user's goal is simply to install Codex Desktop.
3. Repair App Installer dependencies when `winget` or App Installer is missing or outdated.
4. Repair update service locks only when diagnostics show disabled services, `WubLock`, or ACL failures.
5. Treat Store entitlement failures as account state: sign into Microsoft Store or avoid the Store route.
