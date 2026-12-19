# 大笨蛋的博客（Twowra.github.io）

基于 **Hugo + Stack 主题** 构建的个人博客，部署于 GitHub Pages。

## 图形化写作助手（推荐）

直接双击根目录下的 **`打开博客助手.bat`** 即可打开简洁的 Windows 桌面图形界面：
- 一键新建文章、打开本地编辑器、切换草稿/发布、自定义文章分类（增/删/改）
- 可视化编辑「主页 / 归档 / 搜索 / 友链 / 关于」页面与站点标题、副标题、头像
- 自动压缩图片并清除 EXIF 定位隐私，一键生成原比例/并排排版代码
- 图形化选择 Obsidian 笔记并一键脱敏导入
- 一键本地预览、发布前安全体检、构建并推送上线

## 目录结构

- `hugo.toml`：全站配置（语言、短链接、右侧组件、Giscus 评论、安全开关等）
- `assets/img/avatar.png`：站点头像与 Favicon
- `assets/scss/custom.scss`：自定义样式（正文自动首行缩进、宽中栏窄右栏、图片并排等）
- `layouts/_partials/head/custom.html`：安全响应头（CSP、Referrer-Policy、`nosniff`）
- `layouts/_markup/render-link.html`：外部链接自动追加 `rel="noopener noreferrer"`
- `content/post/<slug>/index.md`：每篇文章使用独立 Page Bundle 目录存放正文与配套图片
- `content/page/`：导航页面（归档 `archives`、搜索 `search`、友链 `links`、关于 `about`）
- `tools/BlogStudio.ps1`：图形化博客助手源码
- `scripts/`：底层命令行脚本（`new-post.ps1`、`import-obsidian.ps1`、`preview.ps1`、`security-check.ps1`、`publish.ps1`）

## 常用命令行脚本（可选）

- **安全与隐私体检**：`.\scripts\security-check.ps1`
- **从 Obsidian 导入**：`.\scripts\import-obsidian.ps1 -SourcePath "<你的Obsidian笔记路径>\文章.md" -Slug "my-article" -Category "随笔" -SanitizePaths`
- **本地预览**：`.\scripts\preview.ps1`
- **校验并推送上线**：`.\scripts\publish.ps1 -Message "feat: 新增文章"`
