# 手机「输网址 → 点下载 → 设置信任 → 安装」的完整流程（企业签名 OTA）

你见过的那个流程叫 **企业签名 OTA 安装**，链路是：

```
构建 .ipa → 用企业证书签名 → 放到 HTTPS 服务器(含 manifest.plist)
   → 手机 Safari 打开 itms-services://... 链接 → 点「安装」
   → 设置 → 通用 → VPN与设备管理 → 信任企业开发者 → 打开
```

## 卡点只有一个：签名证书

`.ipa` 必须先被**企业证书**（Apple Developer Enterprise Program，$299/年）或
**付费开发者证书**（$99/年，ad-hoc 需登记 UDID）签名。这个证书只能你提供，或购买。

### 两种落地方式（选一个）

**方式 A：你有企业/付费 Apple 账号**
1. 把本仓库推到 GitHub，Actions 会自动出 `.ipa`（[ios-build.yml](ios/ci/ios-build.yml)）。
2. 在仓库 Settings → Secrets 里填：
   - `IOS_CERTIFICATE_P12_BASE64`（证书 p12 的 base64）
   - `IOS_CERTIFICATE_PASSWORD`
   - `IOS_PROVISIONING_PROFILE_BASE64`（描述文件 base64）
3. 运行 workflow（signing 选 `enterprise` 或 `adhoc`），下载产物 `AgentRemote.ipa`。

**方式 B：找「企业签名平台」代签（最省事，几百块/年）**
1. 用 Actions 先出**未签名** `.ipa`（signing 选 `none`，产物已可用）。
2. 把 `.ipa` 发给签名平台，它们用企业证书重签，返回一个**下载链接**。
3. 手机点那个链接 → 下载 → 设置信任 → 装好。（正是你要的流程）

## OTA 托管（有了签名 .ipa 后，这一步我来/你自己都可）

1. 把签好的 `AgentRemote.ipa` 和 `icon.png` 放到任意 HTTPS 空间（GitHub Releases / 对象存储 / 你的服务器）。
2. 改 [manifest.plist](ios/ota/manifest.plist) 里的 `YOUR_HOST` 为真实地址。
3. 手机 Safari 打开：
   ```
   itms-services://?action=download-manifest&url=https://YOUR_HOST/manifest.plist
   ```
4. 点「安装」→ 下载 → 设置 → 通用 → VPN与设备管理 → 信任 → 完成。

> 注意：企业证书若被苹果吊销，App 会掉签打不开，需要重签重装——这是"输网址下载"这类方式的固有风险。
