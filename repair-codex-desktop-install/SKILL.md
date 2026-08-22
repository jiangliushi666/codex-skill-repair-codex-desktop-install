---
name: repair-codex-desktop-install
description: Diagnose and repair Windows Codex desktop installation failures, including Microsoft Store error 0x00000194, "cannot open this app package" parse errors, App Installer or winget prerequisite failures, Store account entitlement hangs, and Windows Update service locks. Use when Codex needs to install Codex Desktop on Windows through the official installer, bypass a broken Microsoft Store flow, or repair Microsoft Store/App Installer dependencies.
---

# Repair Codex Desktop Install

## Overview

Use this skill for Windows-only Codex Desktop install recovery. Prefer the official installer path when Microsoft Store is broken, then repair Store/App Installer prerequisites only when the user wants the Store route fixed too.

## Workflow

1. Diagnose first unless the user already provided enough current logs.

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\diagnose-codex-desktop-install.ps1
   ```

   Review the generated summary before making changes. Look for Store error `0x00000194`, `.appinstaller` XML parse errors, missing App Installer dependencies, `winget` source failures, Store account entitlement errors, and locked Windows Update services.

2. If Store opens the wrong package type or reports a parse error, install through the official Codex Windows installer.

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install-codex-official.ps1 -Run
   ```

   The official Codex Windows download link currently resolves to a Microsoft-signed executable installer. Save it as `.exe`; do not treat it as an `.appinstaller` XML file.

   **This step is interactive.** The installer opens a Microsoft Store dialog and downloads
   nothing until its download button is clicked. While it waits, `Get-DeliveryOptimizationStatus`
   shows jobs in `Paused` and byte counters stay frozen — that is the dialog waiting for
   confirmation, not a stalled transfer. Do not kill and relaunch the installer on that symptom;
   read the dialog first (see `references/troubleshooting.md`, "Interactive Store download dialog").

3. If the user wants Microsoft Store or `winget --source msstore` repaired, run the prerequisite repair from an elevated PowerShell session.

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-store-prereqs.ps1 -StartStoreServices
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-store-prereqs.ps1 -InstallAppInstallerDependencies
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\repair-store-prereqs.ps1 -RepairUpdateServiceLocks
   ```

   Use `-RunAll` only when the user approves broad Store prerequisite repair. The update service lock repair changes HKLM service registry ACLs and removes `WubLock` values left by Windows Update blocker tools.

4. Retry the Store route only after prerequisites are healthy.

   ```powershell
   winget install --id 9PLM9XGG6VKS --source msstore --accept-source-agreements --accept-package-agreements
   ```

   If the Store route hangs or logs show account entitlement errors such as "The specified account does not exist", have the user sign into Microsoft Store with a primary Microsoft account or stay with the official installer.

## Safety

- Explain before running scripts that require Administrator rights.
- Do not run service-lock repair unless diagnostics show `WubLock`, disabled update services, or ACL/write failures on `wuauserv`, `DoSvc`, or `WaaSMedicSvc`.
- Prefer official sources only: the ChatGPT download page for Codex, Microsoft `get.microsoft.com`, `aka.ms/getwinget`, and the Microsoft `winget-cli` GitHub release for App Installer dependencies.
- Verify the installer Authenticode signature before launching it.
- Keep logs under `%TEMP%` or `%ProgramData%\CodexDesktopInstallRepair`; do not collect secrets.

## Reference

Read `references/troubleshooting.md` when diagnosing a specific error code or deciding which repair option to run.
