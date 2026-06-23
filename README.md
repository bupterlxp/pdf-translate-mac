# PDF 翻译器 (macOS)

一个原生 SwiftUI 小应用，给 [PDFMathTranslate (`pdf2zh`)](https://github.com/Byaidu/PDFMathTranslate) 套了一个简洁的图形界面：拖入 PDF → 选语言 → 一键翻译，**保留原文排版、公式、图表**，完成后可直接打开译文。

## 功能

- 拖拽或点击选择 PDF
- 选择源语言 / 目标语言
- 实时进度条
- 翻译完成后一键 **打开对照版 / 打开纯译文 / 在 Finder 显示**
- 调用本机已安装的 `pdf2zh`，翻译服务与密钥从 `~/.config/PDFMathTranslate/config.json` 读取

## 前置条件

1. 安装 `pdf2zh`（需要 Python 3.11–3.12）：

   ```bash
   pip install uv
   uv tool install --python 3.12 pdf2zh
   ```

2. 配置翻译服务（OpenAI 兼容接口示例），写入 `~/.config/PDFMathTranslate/config.json`：

   ```json
   {
       "translators": [
           {
               "name": "openai",
               "envs": {
                   "OPENAI_BASE_URL": "https://your-endpoint/v1",
                   "OPENAI_API_KEY": "your-key",
                   "OPENAI_MODEL": "your-model"
               }
           }
       ]
   }
   ```

   > ⚠️ `OPENAI_BASE_URL` 必须以 `/v1` 结尾，否则会 404。

## 使用

直接到 [Releases](../../releases) 下载 `PDF翻译器.app.zip`，解压后拖进「应用程序」即可。

首次打开若提示「无法验证开发者」，在 *系统设置 → 隐私与安全性* 里点「仍要打开」，或：

```bash
xattr -dr com.apple.quarantine "/Applications/PDF翻译器.app"
```

## 从源码构建

需要 Xcode（命令行工具即可）：

```bash
./build.sh          # 产物在 build/PDF翻译器.app
```

可选：重新生成图标

```bash
swift tools/gen_icon.swift AppIcon.iconset && iconutil -c icns AppIcon.iconset -o AppIcon.icns
```

## 工作原理

App 本身只负责界面，翻译交给命令行：

```
pdf2zh <input.pdf> -s openai -li <源> -lo <目标> -t 4 -o <输出目录>
```

生成 `<name>-mono.pdf`（纯译文）和 `<name>-dual.pdf`（对照）。

## 许可

仅供个人使用。底层翻译由 [PDFMathTranslate](https://github.com/Byaidu/PDFMathTranslate)（AGPL-3.0）提供。
