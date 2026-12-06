# MAC灵动岛

**不离开当前窗口，也能看歌名、跟歌词、控播放。** MAC灵动岛把网易云音乐和日常小工具收进 Mac 屏幕顶部，听歌、工作和切换应用时都能顺手看一眼。

## 亮点

- **切歌干净利落。** 音乐条保持固定宽度，歌名与歌词在岛内轻轻翻页。
- **歌词跟着音乐走。** 优先匹配网易云音乐的同步歌词。有原文、译文和制作信息时，按播放进度一并呈现，长句可以横向滚动。
- **节奏条跟着声音跳。** 开启后，六根条根据网易云音频的不同频段响应。音频只在本机用于计算。
- **常用小工具随手打开。** 点开灵动岛即可控制播放、开计时器、暂存文件和查看剪贴板。

## 安装

[下载最新版](https://github.com/Diamond623/mac-dynamic-island/releases/latest)

预编译包适用于搭载 Apple 芯片且运行 macOS 15 或更高版本的 Mac。解压后把 **MAC灵动岛.app** 移到「应用程序」。应用采用本地 ad-hoc 签名，未经过 Apple 公证。

应用标识为 `org.macdynamicisland.app`。旧应用的设置、数据、登录项和权限不会迁移。可在 MAC灵动岛的「设置 → 通用」开登录启动。桌面顶部只需运行一份灵动岛应用。

## 从源码构建

在安装 Xcode 26 或更新版本的 Mac 上，从项目目录运行：

```sh
bash Scripts/bundle.sh
```

构建脚本输出 `build/MAC灵动岛.app`，目标架构与构建用的 Mac 一致。图标源在 `Scripts/DrawIcon.swift`。

源码未预设远程更新仓库。维护者可在构建时通过 `MAC_DYNAMIC_ISLAND_REPOSITORY=所有者/仓库` 设置本项目的更新和问题反馈地址。本包未附带任何项目的更新签名密钥。Spotify 的账号登录需要维护者配置自己的注册。

## 许可与来源

部分实现源自 [Isla v0.5.0](https://github.com/ctimothe/isla-mac/releases/tag/v0.5.0)，保留 MIT 著作权和许可声明。本项目独立于上游维护。

[MIT 许可](LICENSE) · [第三方许可声明](THIRD_PARTY_NOTICES.md)
