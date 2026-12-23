# Snapzy

![Snapzy Banner](./banner.png)

一款轻量、原生的 macOS 截图、屏幕贴图（Pin）、图像标注与录屏工具，基于 Swift / AppKit / SwiftUI 构建，支持 macOS 13.0 及以上系统。

## 核心功能

- **多模式截图（Capture）**：支持全屏、选区、窗口、滚动长截图，以及 OCR 文字提取与二维码识别；可在偏好设置中按需开关「冻结屏幕」与「隐藏桌面图标」。
- **屏幕贴图（Pin to Screen）**：Snipaste 风格的置顶无边框贴图窗口：
  - 按截图原始尺寸 1:1 展示，取消放大上限，支持鼠标滚轮与触控板捏合平滑缩放。
  - 鼠标悬停时响应 `⌃C` 复制、`⌘E` 呼出标注编辑器（编辑时自动隐藏，保存后带最新标注重新显示）、双击或 `Esc` 关闭。
  - 支持向屏幕左、右、下、上（可越过菜单栏）任意方向自由拖动。
- **图像标注（Annotate）**：内置箭头、几何图形、文字、序号（支持数字与字母序列）、马赛克/模糊、裁剪（支持向外扩展画布）及拼图功能，所有标注颜色均支持透明度调节。
- **录屏与剪辑（Recording & Video Editor）**：支持区域/全屏录屏（可选系统音频与麦克风），录制完成后可在内置视频编辑器中快速裁剪导出。
- **快速访问与历史记录（Quick Access & History）**：截图后弹出悬浮快捷卡片，支持拖拽到其他应用、一键贴图/复制/标注/上传，并集中管理历史截图与录屏。

## 贴图（Pin）快捷操作

| 操作 | 效果 |
| --- | --- |
| 左键拖动 | 自由移动贴图（支持四边含顶部拖出屏幕） |
| 滚轮 / 双指捏合 | 平滑缩放（无放大上限） |
| `⌃C` | 复制当前贴图到剪贴板 |
| `⌘E` | 在标注编辑器中打开，保存后自动刷新贴图 |
| 双击 / `Esc` | 关闭当前贴图 |

## 安装

### 从 GitHub Releases 下载

前往本仓库的 **Releases** 页面下载最新版本的 `.dmg` 或 `.zip` 安装包，将 `Snapzy.app` 拖入 `/Applications` 即可。

### 本地构建并安装

```bash
# 首次本地构建建议先创建固定自签名证书，避免重编后丢失录屏/麦克风权限
./scripts/create-signing-cert.sh

# 构建并安装到 /Applications/Snapzy.app
make install
```

如遇到系统权限状态异常，可运行 `./reset-permissions.sh` 重置授权记录。

## 开发与发版（Makefile）

**环境要求**：macOS 13.0+、Xcode、GitHub CLI（`gh`，仅发布 GitHub Release 时需要）。

| 命令 | 说明 |
| --- | --- |
| `make help` | 查看所有可用命令与示例 |
| `make version` | 查看当前应用版本号、构建号、最新 Git Tag 与 GitHub Release |
| `make build` | 构建 Release 版 `Snapzy.app` 到 `dist/`（支持 `CONFIG=Debug`、`SIGN=ad-hoc`） |
| `make build-debug` | 构建 Debug 版到 `dist/` |
| `make run` | 构建并启动 Debug 版 Snapzy |
| `make logs` | 启动并实时查看应用日志 |
| `make test` | 运行 XCTest 单元测试 |
| `make install` | 安装到 `/Applications/Snapzy.app`（`dist/` 已有同版本包时免重编） |
| `make package` | 仅本地打包 `.dmg`、`.zip` 与 `SHA256SUMS.txt` 到 `dist/` |
| `make release` | 按当前版本号构建、打包、打 Tag 并发布到 GitHub Release |
| `make release v=1.34.0` | 自动升级版本号与构建号、提交、打 `v1.34.0` Tag 并发布到 GitHub Release |
| `make release-dry-run` | 本地试运行打包流程，不打 Tag 也不上传 |
| `make clean` | 清理 `dist/` 与 `.build/xcode-derived-data`（保留依赖缓存） |

## 项目结构

```text
.
├── Makefile                    # 构建、安装、测试与 GitHub Release 发版入口
├── Snapzy/
│   └── Features/
│       ├── Capture/            # 截图、滚动截图、OCR、二维码识别
│       ├── QuickAccess/        # 悬浮卡片与屏幕贴图（Pin）
│       ├── Annotate/           # 图像标注、裁剪与拼图
│       ├── Recording/          # 屏幕录制与音频采集
│       ├── VideoEditor/        # 内置视频裁剪与导出
│       ├── History/            # 历史记录管理
│       └── Preferences/        # 偏好设置与快捷键
├── SnapzyTests/                # 单元测试
└── scripts/                    # 构建、签名、测试与发版脚本
```
