# TuneLink

把 Mac 变成一台 DLNA 音乐接收器：手机上的音乐 App（华为音乐等）通过「多屏互动 / 投屏」把歌投到 Mac，Mac 原生窗口显示封面、歌词和播放控制。

用 Swift + AppKit 写的原生界面，**不是网页壳**；歌词支持逐字高亮，另有一个 WebGL 歌词舞台。

![主界面](screenshots/main.png)

![图标](screenshots/icon.png)

## 特性

- **DLNA / UPnP MediaRenderer**：SSDP 发现 + AVTransport / RenderingControl / ConnectionManager，手机端可直接投播、暂停、切歌、调音量、拖进度
- **原生 App（AppKit）**：液态玻璃面板、封面取色光晕、悬停弹簧动效、菜单栏状态与歌词
- **歌词**：网易云行级歌词 + AMLL 逐字时间轴（TTML），逐字高亮；没有逐字数据时按字数估算
- **沉浸页**：纯原生全屏歌词，空闲 3 秒自动隐藏所有控件，鼠标移动恢复
- **舞台页**：WKWebView + WebGL 的歌词舞台，5 种效果（流光 / 云阶 / 群唱 / 绘光 / 星尘），逐字高亮与冻结逻辑和原生一致
- **可断开 / 重连**：临时让手机回到本机扬声器，再切回 Mac
- **通用二进制**：arm64 + x86_64，macOS 13+

![舞台](screenshots/stage.png)
![沉浸](screenshots/immersive.png)

## 安装

1. 下载 [TuneLink-1.3.dmg](https://github.com/Huey123-H/TuneLink/releases/download/v1.3.21/TuneLink-1.3.21.dmg)，双击打开
2. 把 `TuneLink` 拖进「应用程序」
3. 目标 Mac 需要先装 **mpv**（推荐）：

   ```sh
   brew install mpv
   ```

   没有 mpv 会退回 ffplay，音量和进度控制会弱一些。
4. 首次运行：**右键 TuneLink → 打开**。App 没有做 Apple 公证，直接双击会被 Gatekeeper 拦。
   如果提示「已损坏」：

   ```sh
   xattr -dr com.apple.quarantine /Applications/TuneLink.app
   ```

5. 打开后 App 会自己拉起内置的接收器（`Contents/Resources/dlna_renderer.py`），端口 47999。
   首次运行 macOS 可能询问「本地网络」权限，选允许。
6. 手机和 Mac 连**同一个 Wi-Fi、同一网段**，在音乐 App 的「多屏互动 / 投屏」里选 **TuneLink**。

> 华为音乐的 Hi-Res 精选专区不支持投播，这是华为侧限制。

### 为什么不能真正「双击直接运行」

macOS 只信任 Apple Developer ID 签名并公证过的 App。这个项目没有付费开发者账号，只能 ad-hoc 签名，所以换一台 Mac 首次打开必须右键。要做成双击无提示，需要 Developer ID（99 美元/年）+ 公证流程。

## 从源码构建

需要 macOS 13+、Xcode Command Line Tools（`swiftc`）、Python 3。

```sh
sh app/build-app.sh
```

生成 `/Applications/TuneLink.app`（没有写权限时退回 `~/Applications`），并自动做 ad-hoc 签名。

## 实现

- `dlna_renderer.py`：Python 标准库实现的 DLNA 渲染器。SSDP 组播、设备描述、SOAP 控制、GENA 事件，播放交给 `mpv`（JSON IPC 控制音量/暂停/seek），无 mpv 时退回 `ffplay`。
- `app/main.swift`：单文件 AppKit 应用。1 秒轮询 `/status`，拉取网易云歌词与 AMLL 逐字时间轴，原生渲染 + WKWebView 舞台。
- 歌词缓存：`~/Library/Caches/TuneLink/lyrics/`（20MB LRU）。

## 华为投播的固有限制

- 华为音乐投到第三方 DLNA 时通常**不发送下一首 URI**（`SetNextAVTransportURI`），渲染器没有队列，无法自己接歌；能否连播取决于手机端是否下发。
- 手机本地文件的投播代理流通常**不可 seek**；TuneLink 会对这类 `Seek` 返回 UPnP 701，手机端会表现为拖不动，这是源的限制。
- 第三方 DLNA 投播需要手机保持亮屏/前台，息屏后华为可能停止代理。

## 已知限制

- 未签名、未公证：换机器首次要右键打开
- 依赖外部 `mpv`，不随 App 分发
- 无自动更新
- 只做了投播接收，不做音乐库管理

## 第三方与免责声明

- 本项目以 MIT 许可发布，代码为原创；没有复制 Mineradio / Folia / JIZURA 等项目的代码。
- **不包含**任何音乐、封面、歌词文件。歌词和封面在运行时从第三方接口获取，版权归原权利人；接口的可用性和使用条款由提供方决定。
- 与华为、网易云音乐、Apple 均无关联；文中提到的产品名称仅用于说明兼容性。
- `mpv` / `ffplay` 由用户自行安装，遵循其各自许可证。
- 「TuneLink」这个名称可能与其他产品重名，公开分发前请自行做商标检索。

## 目录结构

```
app/
  main.swift        # AppKit 应用（界面、歌词、舞台）
  build-app.sh      # 编译 + 打包 .app
  AppIcon.icns
dlna_renderer.py    # DLNA 渲染器（Python 标准库 + mpv）
scripts/
  build-dmg.sh      # 用已构建的 App 生成 DMG
tools/
  make_icon.swift   # 图标生成脚本（CoreGraphics）
screenshots/
```

## 构建 DMG

```sh
sh app/build-app.sh
sh scripts/build-dmg.sh   # 输出 dist/TuneLink-<版本>.dmg
```

## 隐私与第三方

- [隐私说明](PRIVACY.md)：不收集数据；会请求网易云与 AMLL 接口获取歌词/封面
- [第三方与法律说明](THIRD_PARTY_NOTICES.md)：歌词版权、mpv 依赖、名称与图标说明

## License

MIT
