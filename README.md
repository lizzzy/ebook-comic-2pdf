# ebook-comic-2pdf
批量漫画电子书提取图片、变换方向、合成PDF脚本（PowerShell）

> 支持输入格式： `.epub` / `.azw3` / `.pdf`
> 依赖工具： 7-Zip、Calibre(ebook-convert)、ImageMagick(magick)、Poppler(pdfimages / pdftocairo)

## ✨ 功能特性
- 读取独立 `config.ini` 配置文件，换电脑只修改配置，不用改动脚本代码
- 支持多种图像变换模式（旋转、镜像翻转）
  1. 向右顺时针旋转90°
  2. 向左逆时针旋转90°
  3. 180°旋转（上下+左右同时翻转）
  4. 水平左右镜像翻转（flop，角度不变）
  5. 垂直上下镜像翻转（flip，角度不变）
- 倒计时自动选择：默认选项，超时自动执行，无需人工干预
- 自动过滤指定封面图片
- epub：改zip解压提取图片
- azw3：调用 Calibre `ebook-convert.exe` 先转epub再提取（**无DRM书籍**，带DRM会转换失败）
- PDF：优先 `pdfimages` 提取内嵌图片；提取失败自动降级为 `pdftocairo` 逐页渲染图片
- 自动清理临时文件

## 📋 前置依赖安装
1. **7-Zip**
   官网：https://www.7-zip.org/
2. **Calibre**（带 ebook-convert.exe）
   官网：https://calibre-ebook.com/
3. **ImageMagick**（magick命令）
   官网：https://imagemagick.org/
4. **Poppler**（pdfimages、pdftocairo）
   Github：https://github.com//oschwartz10612/poppler-windows
   > 解压后把 bin 目录加入系统环境变量 PATH

## ⚙️ 配置说明 `config.ini`
打开 `config.ini`，里面每一项附带中文注释，按需修改路径与参数
```ini
[ToolPath]
; 7-Zip主程序完整路径
sevenZipPath=D:\Program Files\7-Zip\7z.exe
; Calibre ebook-convert.exe 完整路径
ebookConvertPath=D:\Program Files\Calibre Portable\Calibre\ebook-convert.exe
; ImageMagick magick.exe 完整路径，如果已经加入PATH，直接填 magick
magickExePath=magick
;如果 magick 不在环境变量，写完整路径，如
;magickExePath=D:\Program Files\ImageMagick-7.1.1-Q16-HDRI\magick.exe

[Image]
; 需要识别处理的图片后缀，逗号分隔
imgExtensions=.jpg,.jpeg,.png,.webp

[CoverFilter]
; 需要自动删除的封面文件名，逗号分隔
coverList=cover.jpeg,00002.jpeg

[Rotate]
; 默认变换选项编号
defaultSelect=1
; 倒计时等待秒数，超时自动使用默认选项
timeoutSec=5

[FileSupport]
; 支持处理的电子书后缀
supportExts=.epub,.azw3,.pdf

```

**变换选项对照表**

| 序号 | 功能               | ImageMagick 参数 |
| :--- | :----------------- | :--------------- |
| 1    | 向右顺时针旋转 90° | `-rotate 90`     |
| 2    | 向左逆时针旋转 90° | `-rotate 270`    |
| 3    | 180° 旋转          | `-rotate 180`    |
| 4    | 水平左右镜像翻转   | `-flop`          |
| 5    | 垂直上下镜像翻转   | `-flip`          |

## 🚀 使用方法

1. 将 `config.ini`、`ebook_img2pdf.ps1`、`run.bat` 放到同一个文件夹
2. 把需要处理的 `epub/azw3/pdf` 漫画文件放在该目录
3. 双击 `run.bat` 启动脚本
4. 根据提示选择变换序号，等待倒计时；不输入则自动使用默认配置
5. 处理完成后，同目录输出同名 `.pdf` 文件

## ⚠️ 重要注意事项

1. **azw DRM 限制**：加密带 DRM 的 azw3 无法转换，必须提前在 Calibre 使用 DeDRM 插件解密
2. PDF 两种抽取逻辑区别
   - pdfimages：抽取 PDF 内部嵌入图片，画质无损、速度快；仅适合扫描漫画 PDF
   - pdftocairo：页面渲染成图片，矢量 PDF / 无法抽图时自动兜底，速度慢
3. 临时目录 `tmp_xxx` 脚本处理完毕会自动删除，不用担心残留
4. 脚本使用 UTF-8 with BOM 编码保存，避免中文乱码

## 📄 文件清单

```
ebook-comic-2pdf/
├── README.md
├── config.ini
├── ebook_img2pdf.ps1
└── run.bat
```

## 📜 License

MIT
