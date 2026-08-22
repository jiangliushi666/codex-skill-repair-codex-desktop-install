# tools

存放这次排障过程中用到的外部工具，**不属于 skill 的自动执行路径**。SKILL.md 里的脚本不会调用这里的任何东西，需要时由人手动解压运行。

## fetch-msstore.zip

| 项 | 值 |
| --- | --- |
| 解压后内容 | `fetch-msstore.exe`（5,694,464 字节） |
| zip SHA256 | `85fb9b2354ce70bfe122298d0d782b41e007bc9491c6f4c74ab8c8f6a6bac92e` |
| exe SHA256 | `890af24a772d9d12fc7657e4075af0f62421ac95ff8c9b1ab017584b2207b4ce` |
| 构建方式 | Rust，命令行参数用 `clap` |
| 访问的服务 | `fe3.delivery.mp.microsoft.com`（微软 FE3 分发接口） |
| 版本资源 | 无 |
| Authenticode 签名 | 无 |

用途：绕过 Microsoft Store 图形界面，直接向微软 FE3 分发接口请求 Store 包的下载地址。当 Store 客户端本身打不开（`0x00000194`）或被账号权益状态卡住时，可以用它把 msix/appx 包捞下来再本地安装。

### 注意

这个 exe 没有数字签名，也不是微软官方发布的工具，来源是第三方。它和 `repair-codex-desktop-install` 里脚本的取向不一致——那些脚本只从官方地址下载并强制校验签名为 Microsoft Corporation。要用这个工具前请自行判断信任问题，运行前建议先核对上面的 SHA256。
