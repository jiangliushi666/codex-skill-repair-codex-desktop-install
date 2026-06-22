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
