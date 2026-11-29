# Brewo — Homebrew GUI for HarmonyOS

基于 [BrewUI](https://github.com/Homebrew/BrewUI) 界面设计的鸿蒙原生包管理 GUI。纯 ArkTS 实现，界面 1:1 复刻 BrewUI 的设计系统。

> 名称来源：Homebrew 的安装目录就叫 Brewo（酒窖）。

## 当前版本：v0.2.0 — BrewUI Homebrew-7 UI 对齐

基于用户提供的 13 张真实 BrewUI H7 截图,对界面做了逐项对齐:
- 侧边栏线框图标(替换彩色 emoji)、CTA 按钮改系统蓝
- 包行类型图标(橙 FORMULA / 蓝 CASK)、OUTDATED 徽章 + 版本箭头
- 详情面板:No selection 空状态、Upgrade/Uninstall 按状态切换、blocking uninstall、Terminal command 卡片
- Upgrades:全局 brew upgrade 框、蓝色 Upgrade All、Everything up to date 空状态
- Discover:Trending、N packages match、Popular 分组、installs(30d)、搜索焦点环
- Doctor:三栏、Copy output/Run Again、大绿勾空状态、issue 列表 + 详情
- 卸载确认对话框、Console 绿点历史 + Save/Copy/Clear + Ready 栏

## 开发版

- 发现页搜索 Harmonybrew 在线目录，展示近 30 天下载量、主页、依赖与安装命令。首次加载时显示列表和详情骨架屏。
- Harmonybrew 命令由 Harbor 托管的本机服务执行。控制台显示命令输出、退出状态和取消操作。
- 外观默认跟随系统，也可保存独立的浅色或深色设置。

---

## 历史阶段：Phase 2 — 实时 brew 数据（P1）

已完成：
- 6 个页面，布局与视觉对齐 BrewUI：Installed / Upgrades / Discover / Services / Doctor / Configuration
- BrewUI 设计系统 1:1 移植：品牌琥珀色 `#E8971C`、语义状态色、8pt 间距网格、字体层级
- 三栏布局：侧边栏 220pt + 包列表 + 详情面板，底部可折叠 Console
- **native 桥（libbrewo_bridge.so）**：移植自 Harbor，spawn/pidfile/kill
- **实时数据**：HAP 内执行 `brew info --installed --json=v2`，加载 280 个已安装包（真机验证）
- Brewo 品牌：琥珀色酒桶图标，bundle id `com.social4hyq.brewo`

### 关键技术点（HAP 内跑 brew 的坑）
1. 必须用 `~/.harmonybrew/bin/brew` **symlink** 调用——直接调 `Homebrew/bin/brew` 会导致 prefix/brewo 推导错误、返回空结果
2. `zsh --no-rcs --no-global-rcs -c 'cd <home> && exec brew …'`——避开 `~/.zshenv` 噪声 + brew 的 cwd 可读性检查
3. 干净 env 注入 HOME/PATH/TMPDIR/HOMEBREW_TEMP，关闭 auto-update/color/analytics
4. 输出重定向到沙箱日志，UI 异步轮询 pidfile + 读回解析

全部 6 页已接实时数据：
- ✅ Installed / Upgrades（`brew info --installed --json=v2`）
- ✅ Doctor（brew doctor --json，6 findings）
- ✅ Configuration（brew config，31 items）
- ✅ Services（**Harbor 回环 IPC**，读 Harbor HAP 托管的真实服务状态；Harmonybrew 的 `brew services` 在鸿蒙无实现，故改走 Harbor）

写命令（install/uninstall/upgrade）：
- ✅ 通过 native 桥执行，shell 包装捕获退出码（`.exit` 文件），stdin 接 /dev/null 避免交互卡死
- ✅ 取消用 `killGroup(pgid, sig)` 杀整个进程组（brew 的 curl/git 子进程一并回收）
- ✅ 完成后自动刷新包数据，Console 实时 tail 日志

未实现（后续阶段）：
- Console 富文本渲染（当前纯文本 tail）/ streaming push（当前轮询）

## 构建与安装

需要 debug profile（`CUSTOM_SANDBOX` + `READ_WRITE_USER_FILE` ACL）：

```sh
bash build-all.sh
```

- 签名工程：`~/.app-installer/projects/com.social4hyq.brewo`
- HAP 产物：`dist/brewo-signed.hap`

### 终端侧 Harmonybrew 执行端

`brewo-host` 监听 `127.0.0.1:19877`。HAP 启动时会探测该端口：已有执行端就直接复用，否则才自行 spawn 一个。

**建议由终端用户启动执行端**，因为 `hdc` 的 target 注册按 uid 隔离：HAP 自己 spawn 的执行端是 app uid，看不到 hdc 设备，导致「桌面应用」页只能显示「状态未知」。终端用户在 `hdc` 组，能正常查询设备。

把下面一行加入 `~/.shellrc`（用实际安装路径），登录时自动启动并完成配对：

```sh
nohup "$HOME/.harmonybrew/bin/brewo-host-up" >/dev/null 2>&1 &
```

`brewo-host-up` 是幂等的：已有本用户的执行端就直接返回，否则替换旧进程、启动并把配对 token 送进 HAP 私有目录。手动执行也可以：

```sh
~/.harmonybrew/bin/brewo-host-up
```

在 Brewo 的「配置 → Tap 信任」授权或撤销 tap / formula。Harmonybrew 将信任记录保存在宿主用户配置中，HiShell 保持使用自己的配置。

## 数据文件

`entry/src/main/ets/data/PackagesData.ets` 由 `brew info --installed --json=v2` 导出精简生成：
```sh
brew info --installed --json=v2 > /tmp/all.json
# 用脚本提取 name/desc/version/license/tap/deps/outdated/installTime 等字段
```

## 后续路线

见 `~/HarmonyPC/Workspace/openspec/specs/brewui-ohos-feasibility.md` 的完整可行性分析：

- **P0（本阶段）** 只读仪表盘 ✅
- **P1** 长任务执行层（native job helper：退出码回写 / 进程组取消 / stdout 回流）
- **P2** 发现页接 Harmonybrew 在线目录 ✅
- **P3** Console 富文本、Doctor 实时诊断

## 合规

界面设计参考 BrewUI（AGPL-3.0），但本项目为独立 ArkTS 重写，仅借鉴功能划分与设计 token，未复制其 Swift 源码，无 AGPL 衍生义务。brew 命令输出作为数据处理。
