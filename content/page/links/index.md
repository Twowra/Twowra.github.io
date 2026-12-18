---
title: "友链"
slug: "links"
links:
  - title: Hugo Theme Stack
    description: 本站使用的简洁卡片式 Hugo 主题官方文档
    website: https://stack.jimmycai.com
  - title: GitHub 主页
    description: Twowra 的代码仓库与项目主页
    website: https://github.com/Twowra
menu:
    main:
        weight: -50
        params:
            icon: link
comments: false
---

想添加友链时，只需在本页上方 frontmatter 的 `links:` 列表下新增一条记录：

```yaml
  - title: 朋友的站点名
    description: 一句话简介
    website: https://example.com
    image: https://example.com/avatar.png  # 也支持把头像放在本目录下写相对文件名
```
