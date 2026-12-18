+++
title = 'Sunshine + ParsecVDisplay 平板副屏使用教程'
slug = 'sunshine-parsec-virtual-display'
date = 2026-12-12T00:00:00+08:00
draft = false
categories = ['技术笔记']
tags = ['Sunshine', 'ParsecVDisplay', 'Moonlight', '平板副屏', '串流']
description = '利用 ParsecVDisplay 创建虚拟副屏，配合 Sunshine 与 Moonlight 将平板变成 Windows 电脑的低延迟无线扩展副屏。'
+++

利用 **ParsecVDisplay** 在 Windows 电脑上创建一个虚拟副屏，再通过 **Sunshine（主机端）+ Moonlight（平板客户端）** 将该虚拟副屏低延迟无线串流到平板，即可把平板当作电脑的无线扩展副屏使用。

---

## 一、环境与已完成配置总览

> [!note] 当前主机环境与已就绪组件
> - **电脑系统与硬件**：Windows 64 位（AMD64 / x64 架构，Intel i7-136xx + NVIDIA 独显；Sunshine 日志已识别 `h264_nvenc`、`hevc_nvenc`、`av1_nvenc` 硬件编码器）
> - **Sunshine（服务端）**：`v2026.914.233613` 已安装至 `C:\Program Files\Sunshine\`，服务 `SunshineService` 自动运行，后台监听端口 `47984 / 47989 / 47990 / 48010`
> - **简体中文界面**：已启用官方内置 `locale = zh`（位于 `C:\Program Files\Sunshine\config\sunshine.conf`），无需额外翻译插件
> - **管理入口**：可通过桌面 Sunshine 快捷方式或浏览器访问 `https://localhost:47990`
> - **ParsecVDisplay 安装程序**：`v0.45.1`（从 GitHub `nomi-san/parsec-vdd` Releases 下载）
> - **平板客户端**：需在平板上安装 **Moonlight**（App Store / 各大应用商店或 GitHub Releases）

---

## 二、第一步：初始化 Sunshine（中文控制台）

1. 双击桌面快捷方式 **`Sunshine`**，或在浏览器地址栏打开：
   `https://localhost:47990`
2. **放行本地自签名证书**：首次打开浏览器会提示“你的连接不是专用连接”，点击 **高级 → 继续前往 localhost（不安全）** 即可（这是本机控制台的本地 HTTPS 证书，属于正常现象）。
3. **设置管理员账号和密码**：首次进入网页会要求创建用户名与密码，创建并登录后即可看到简体中文管理界面（顶部导航包含 `首页`、`Pin 码`、`应用程序`、`配置`、`故障排除`）。

> [!tip] 提示
> 若日后需要切换语言，可在顶部菜单 `配置` → `A. 概况` → `语言区域` 中修改。当前已预设为 `zh`（简体中文）。

---

## 三、第二步：安装 ParsecVDisplay 并添加虚拟副屏

1. 从 GitHub Releases 下载并运行 `ParsecVDisplay-v0.45-setup.exe` 进行安装。

> [!warning] 关于 Windows 安全提示（官方已知现象）
> `ParsecVDisplay-v0.45-setup.exe` 官方未购买代码签名证书，Windows SmartScreen 或 Defender 可能会弹出未知发布者拦截提示。确认安装包来源为官方 `nomi-san/parsec-vdd` 发布页（`v0.45.1`）后，点击 **更多信息 → 仍要运行** 即可正常安装。

2. 按照安装向导完成虚拟显示驱动（Parsec Virtual Display Adapter）与桌面托盘管理程序的安装。
3. 打开 **ParsecVDisplay**（系统托盘或开始菜单），点击 **`Add Display`** 添加 1 个虚拟显示器。

---

## 四、第三步：在 Windows 中将虚拟屏设为“扩展副屏”

1. 右键桌面空白处 → **显示设置**（或打开 **系统 → 显示**）。
2. 在多显示器选项中选择 **扩展这些显示器**（不要选“复制”）。
3. 选中新增的虚拟显示器（通常编号为 2），用鼠标拖动排列它与笔记本/主屏的相对位置（例如放在主屏右侧或下方，与你平板实际摆放方向一致），然后点击 **应用**。
4. 为虚拟副屏调整显示参数（建议贴合平板屏幕比例与观感）：
   - **分辨率**：按平板长宽比选择（常见如 `2560 × 1600`、`2560 × 1440` 或 `1920 × 1200`；设置略低于平板原生分辨率或配合缩放会更清晰省电）
   - **刷新率**：在 ParsecVDisplay 或 Windows「高级显示器设置」中设为 `60 Hz` 或 `120 Hz`
   - **缩放与布局**：建议 `125%` ~ `175%`（平板屏幕较小，适当放大文字更护眼）

---

## 五、第四步：在 Sunshine 中指定只串流虚拟副屏

为了让平板连接后**只显示虚拟副屏画面**而不影响电脑主屏操作，需要在 Sunshine 中指定 `显示器 ID`：

### 1. 查询虚拟副屏的准确显示器 ID（Output Name）
不要凭空猜测编号，按以下任一方式查看实测 ID：
- **方式 A（命令行工具）**：在终端或 `Win + R` 运行以下命令查看每个显示器的 `Output Name`（例如 `\\.\DISPLAY1`、`\\.\DISPLAY2` 等）：
  ```powershell
  & "C:\Program Files\Sunshine\tools\dxgi-info.exe"
  ```
- **方式 B（Web 控制台日志）**：打开 Sunshine 网页控制台 → `故障排除` 选项卡，查看启动日志中检测到的显示器列表及对应 ID，分辨出哪一个是主屏、哪一个是 ParsecVDisplay 虚拟屏（可根据分辨率/刷新率区分）。

### 2. 在 Sunshine 中绑定虚拟屏
1. 打开 Sunshine 控制台 → `配置` → `音频/视频`。
2. 找到 **`显示器 ID`**（`output_name`），填入上一步查到的虚拟副屏 ID（仅留空时默认捕获主屏）。
3. **音频选项建议**：作为副屏使用时，通常希望声音继续从电脑音箱/耳机播放，可在 `音频/视频` 中关闭 **`串流音频`**（避免声音跑到平板上或出现回声）。
4. **编码器建议（NVIDIA 显卡）**：切换到 `NVIDIA NVENC 编码器` 选项卡，一般保持默认即可（`性能预设` 默认最快、`二次编码模式` 默认 1/4 分辨率）；若遇到高负载下编码卡顿，可留意硬件加速 GPU 调度相关选项。
5. 拉到页面底部点击 **保存**，再点击 **应用** 使配置生效。

---

## 六、第五步：平板端安装 Moonlight 并配对使用

1. **安装 Moonlight**：
   - **iPad**：在 App Store 搜索并安装 **Moonlight Game Streaming**
   - **Android / 鸿蒙平板**：从 GitHub Releases（`moonlight-stream/moonlight-android`）或应用商店下载安装 **Moonlight**
2. **连接同一局域网**：确保电脑与平板处于同一局域网下（强烈建议平板连接 **5 GHz Wi-Fi**，或通过 USB 网络共享降低延迟）。
3. **搜索主机并配对**：
   - 打开平板上的 Moonlight，等待自动发现你的电脑名称（若未自动出现，可手动添加电脑的局域网 IP）。
   - 点击主机图标，平板屏幕会显示一个 **4 位数字 PIN 码**。
   - 在电脑浏览器打开 Sunshine 控制台 → 顶部 **`Pin 码`** 页面，输入该 4 位 PIN 码及设备名称并提交，即完成配对。
4. **推荐的平板端 Moonlight 设置**：
   - **分辨率**：与 Windows 中为虚拟副屏设置的分辨率保持一致
   - **帧率**：`60 FPS`（或平板支持且虚拟屏也设为 120Hz 时选 `120 FPS`）
   - **视频码率**：局域网 5GHz Wi-Fi 建议 `20 ~ 50 Mbps`（办公文档/网页 `15 ~ 30 Mbps` 足够清晰且流畅）
   - **视频解码器 / 编码格式**：优先 `HEVC (H.265)` 或 `AV1`（本机 NVIDIA 显卡均支持）
   - **音频**：在 Moonlight 中也可勾选“静音”或“在主机上播放”
   - **触控 / 鼠标模式**：根据需求选择触控板模式或直接触控；配合电脑鼠标跨越屏幕边界拖入副屏最顺手
5. **开始副屏串流**：在 Moonlight 中点击主机内的 **Desktop** 即可将虚拟副屏画面投到平板上；此时用电脑鼠标往虚拟屏方向移动，就能把窗口拖到平板上使用。

---

## 七、第六步：日常收尾与常见问题排错

### 1. 用完副屏后怎么关闭？
- 先在平板上退出 Moonlight 串流，再在电脑托盘的 **ParsecVDisplay** 中点击 **`Remove`** 移除虚拟显示器。
- **为什么要移除？** 如果不移除虚拟屏，Windows 会认为它依然连着一台显示器，后续新打开的软件窗口可能会出现在看不见的虚拟副屏上。
- **窗口跑到副屏拉不回来怎么办？** 先点击任务栏对应窗口图标激活它，再按快捷键 **`Win + Shift + ←`** 或 **`Win + Shift + →`**，即可把窗口瞬间移回主屏。

### 2. Moonlight 搜不到电脑或连不上？
- 检查 `SunshineService` 服务是否正在运行（可通过桌面 `Sunshine` 快捷方式或系统服务确认）。
- 检查 Windows 防火墙是否放行了 Sunshine（涉及端口：TCP `47984`、`47989`、`47990`、`48010` 及 UDP `47998~48000`、`48002`、`48010`）。
- 若电脑开启了代理软件的全局/TUN 模式，可能影响局域网设备发现或连接，建议确保局域网网段走直连（Bypass LAN）。

### 3. 串流画面卡顿或模糊？
- 确保平板连接的是 **5 GHz Wi-Fi**（2.4 GHz 干扰多、延迟高）。
- 在 Moonlight 设置中适当提高视频码率，并确认 Sunshine 的编码器使用的是 `NVIDIA NVENC` 而非 CPU 软件编码。
- 确认 Windows 虚拟副屏分辨率与 Moonlight 设置一致，避免非等比缩放导致文字发虚。
