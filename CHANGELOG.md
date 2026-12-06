# Changelog

## 1.3.1 — 2026-12-07

- 修复 AMLL 歌词把翻译和罗马音拼进主歌词的问题（现在只保留主语言）
- 修复舞台页空闲隐藏后，在 WebView 上移动鼠标无法恢复控件（新增 JS hover 消息）
- 原生沉浸页控件下方增加渐隐遮罩，减少控件与歌词重叠
- 版本号 1.3.1

## 1.3 — 2026-12-07

- 改名为 TuneLink，Bundle id 改为 `local.dsh.tunelink`
- App 内置 DLNA 渲染器（`Contents/Resources/dlna_renderer.py`），启动时自动拉起，退出时停止
- 通用二进制（arm64 + x86_64），ad-hoc 签名，提供 DMG
- 修复：沉浸模式空闲隐藏后按 Esc 退出，窗口红绿灯不恢复
- 修复：从空闲隐藏状态进入沉浸/舞台时控件仍隐藏
- 修复：主窗口误用沉浸用的 140px 模糊，导致背景发白
- 修复：Dock 里残留旧应用名「栖音」的失效条目
- 图标：加大音符、蓝紫渐变、白描边、双层描边与星点，提高小尺寸对比度

## 1.2

- 原生沉浸页：上下各 5 句、按字号动态排布，空闲 3 秒隐藏全部控件
- 逐字高亮改用 AMLL 时间轴，暂停时进度冻结
- 舞台页 5 种效果：流光 / 云阶 / 群唱 / 绘光 / 星尘
- 音量、暂停、seek 改走 mpv JSON IPC，实时生效
- 断开 / 重连

## 1.0

- 首个可用版本：SSDP + AVTransport/RenderingControl/ConnectionManager，ffplay/mpv 播放
