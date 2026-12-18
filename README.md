# 大笨蛋的博客（Twowra.github.io）

基于 **Hugo + Stack 主题** 构建的个人博客，部署于 GitHub Pages。

## 目录结构

- `hugo.toml`：全站配置（语言、短链接、右侧组件、Giscus 评论、社交图标等）
- `assets/img/avatar.png`：站点头像与 Favicon
- `assets/scss/custom.scss`：自定义样式（正文自动首行缩进两格等）
- `content/post/<slug>/index.md`：每篇文章使用独立 Page Bundle 目录存放正文与配套图片
- `content/page/`：导航页面（归档 `archives`、搜索 `search`、友链 `links`、关于 `about`）
- `content/categories/`：分类定义与低饱和度胶囊配色（`动画漫谈`、`技术笔记`、`随笔`）
- `scripts/`：Windows PowerShell 一键写作、导入、预览与发布脚本

## 写作与图片约定

1. **一文一目录（Page Bundle）**：文章统一放在 `content/post/<英文slug>/index.md`，配套图片直接放同目录并在正文写 `![图注](图片名.jpg "图注")`，Stack 会自动完成响应式缩放与点击灯箱放大。
2. **并排双图**：两张图片写在同一行用空格隔开即可自动并排：
   ```markdown
   ![左图](a.jpg "左图") ![右图](b.jpg "右图")
   ```
3. **自动首行缩进**：正文纯文字段落会由 CSS 自动缩进两格，无需再手动输入 `&emsp;`。若某段居中文字或视频不需要缩进，可使用 `<p class="no-indent" ...>`。

## 常用脚本（PowerShell）

- **新建文章**：
  ```powershell
  .\scripts\new-post.ps1 -Slug "my-new-post" -Title "文章标题" -Category "动画漫谈" -Tags @("动画","随笔")
  ```
- **从 Obsidian 导入文章**（支持自动复制本地图片及路径脱敏）：
  ```powershell
  .\scripts\import-obsidian.ps1 -SourcePath "C:\Users\TWOWR\Desktop\记事\ob\文章.md" -Slug "my-article" -Category "技术笔记" -SanitizePaths
  ```
- **本地预览**（包含草稿）：
  ```powershell
  .\scripts\preview.ps1
  ```
- **校验并一键推送上线**（自动识别本地 Git）：
  ```powershell
  .\scripts\publish.ps1 -Message "feat: 新增文章"
  ```
  > 加 `-DryRun` 参数可仅执行构建检查与状态预览，不实际提交或推送。
