# repair-codex-desktop-install

这是一个 Codex skill，用来处理 Windows 上 Codex 桌面版安装失败的问题，尤其是 Microsoft Store 打不开、`0x00000194`、以及“无法打开此应用包，解析出错”。

## 这次实际做了什么

这次机器上的 Store 路线失败后，处理路径是：

1. 确认 OpenAI/ChatGPT 官方下载页里的 Codex Windows 下载入口指向 Microsoft `get.microsoft.com` 的安装器地址。
2. 避开 Microsoft Store 页面，直接下载官方 Codex Windows 安装器：`https://get.microsoft.com/installer/download/9PLM9XGG6VKS?cid=website_cta_psi`。
3. 发现这个地址返回的是 Microsoft 签名的 `Store Installer` 可执行文件，而不是可按 XML 解析的 `.appinstaller` 文件，所以必须保存/重命名为 `.exe` 后运行。
4. 诊断并修复过 Store/App Installer 前置条件：App Installer/winget、VCLibs/Windows App Runtime 依赖、以及 Windows Update 相关服务。
5. 发现 `wuauserv`、`DoSvc`、`WaaSMedicSvc` 被类似 Windows Update Blocker 的工具锁住，注册表里有 `WubLock=1`，并且服务注册表 ACL 异常；用 SYSTEM 一次性计划任务恢复 ACL、删除 `WubLock`、把服务改回手动启动。
6. Store/winget 的 msstore 路线后续仍可能被 Microsoft Store 账号权益状态卡住，所以最终采用官方安装器完成 Codex 桌面版安装。

## Skill 内容

```text
repair-codex-desktop-install/
  SKILL.md
  agents/openai.yaml
  scripts/
    diagnose-codex-desktop-install.ps1
    install-codex-official.ps1
    repair-store-prereqs.ps1
  references/
    troubleshooting.md
```

## 附带工具

```text
tools/
  fetch-msstore.zip    # 解压得到 fetch-msstore.exe，直连微软 FE3 接口抓 Store 包
  README.md            # 校验和、来源与信任说明
```

不属于 skill 的执行路径，需要时手动解压使用。

## 安装到 Codex

把 skill 目录复制到你的 Codex skills 目录：

```powershell
Copy-Item -Recurse -Force .\repair-codex-desktop-install "$env:USERPROFILE\.codex\skills\repair-codex-desktop-install"
```

然后在 Codex 里这样调用：

```text
Use $repair-codex-desktop-install to diagnose and repair Codex desktop installation on Windows.
```

## 手动使用脚本

先做只读诊断：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\repair-codex-desktop-install\scripts\diagnose-codex-desktop-install.ps1
```

如果只是要装上 Codex 桌面版，优先走官方安装器：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\repair-codex-desktop-install\scripts\install-codex-official.ps1 -Run
```

如果还要修复 Microsoft Store/App Installer，请用管理员 PowerShell 按需运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\repair-codex-desktop-install\scripts\repair-store-prereqs.ps1 -StartStoreServices
powershell -NoProfile -ExecutionPolicy Bypass -File .\repair-codex-desktop-install\scripts\repair-store-prereqs.ps1 -InstallAppInstallerDependencies -InstallOrUpdateAppInstaller
powershell -NoProfile -ExecutionPolicy Bypass -File .\repair-codex-desktop-install\scripts\repair-store-prereqs.ps1 -RepairUpdateServiceLocks
```

`-RunAll` 会组合执行依赖安装、服务启动、服务锁修复和 Store cache reset，只建议在你明确要修复 Store 路线时使用。

## 安全说明

- `diagnose-codex-desktop-install.ps1` 是只读诊断脚本。
- `install-codex-official.ps1` 只从官方 Microsoft 下载地址获取安装器，并在运行前校验 Authenticode 签名必须为 Microsoft Corporation。
- `repair-store-prereqs.ps1` 需要管理员权限，可能修改 HKLM 下 Windows Update 相关服务的 ACL、`Start` 值和 `WubLock` 值。
- skill 的脚本自身不携带任何安装包，所有安装文件都在运行时从官方来源下载。
- 唯一的例外是 `tools/fetch-msstore.zip`，那是一个第三方、无数字签名的工具，脚本不会调用它，只在需要手动捞 Store 包时用。详见 `tools/README.md`。
