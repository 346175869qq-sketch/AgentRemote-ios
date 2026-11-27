# 在 Mac 上装到 iPhone（最短路径）

iOS 必须用 macOS + Xcode + Apple 签名编译安装，Windows 无法生成可安装的 .ipa。
以下是在 Mac 上的最少操作。桌面桥接那边我已全部配好并在后台运行。

## 第 1 步：装 XcodeGen（一次性）

```bash
brew install xcodegen
```

## 第 2 步：生成并打开工程

把 `AgentRemote/ios/` 目录拷到 Mac（U 盘 / 网盘 / git 都行），然后：

```bash
cd ios
xcodegen generate
open AgentRemote.xcodeproj
```

## 第 3 步：签名 + 真机运行

1. Xcode 打开后，点左侧 `AgentRemote` 工程 → **Signing & Capabilities**。
2. 勾选 **Automatically manage signing**，**Team** 选你的 Apple ID（免费账号即可，7 天续签）。
3. 用数据线连 iPhone，顶部设备选你的手机，点 **▶ Run**。

## 第 4 步：连上桌面

App 打开后进「连接」页：
- 地址：`http://192.168.1.8:8787`（你电脑的局域网 IP，已确认）
- token：`ab79285e16cdf043`

主界面 **DSH 标签页** = 不卡的 DSH 界面；底部「上传图片」从相册传图。

## 说明

- **免费 Apple ID**：签名 7 天过期，到期重连电脑再 Run 一次即可；付费开发者（$99/年）一年有效。
- **想让 DSH 界面在 App 里直接显示**（否则 DSH 标签页会 401）：还需要把桌面 `dsh web` 打印的
  完整 URL 贴到桌面 `bridge/config.json` 的 `agents.dsh.webUrl` 一处（含 `?token=`）。
  其它功能（任务状态 / 上传图片 / 屏幕镜像 / 推送）不需要这个 token。

## 没有 Mac 的替代

- **手机 Safari** 直接开 `http://192.168.1.8:8787/`（DSH 界面需先配好 token；任务状态页不可用，
  但能验证桥接连通）。
- 用 **TestFlight / 云打包**（如 Codemagic、GitHub Actions macOS runner）——仍需 Apple 账号，
  但可以不用本地 Mac。
