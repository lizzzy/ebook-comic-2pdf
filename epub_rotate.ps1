<#
多格式漫画电子书批量提取图片、变换方向合成PDF
读取 config.ini 配置文件
支持格式：epub / azw3 / pdf
变换选项：
1=向右顺时针90°
2=向左逆时针90°
3=180°旋转
4=水平左右镜像翻转 flop
5=垂直上下镜像翻转 flip
修复：Poppler(pdfimages/pdftocairo)中文路径乱码I/O错误，临时目录使用数字序号
更新：处理成功的源文件移动到 Processed 文件夹，不再加 _processed 后缀
#>
$iniFile = Join-Path $PWD "config.ini"
if (-not (Test-Path $iniFile)) {
    Write-Host "ERROR：找不到 config.ini，请和脚本放在同一目录" -ForegroundColor Red
    pause
    exit 1
}

# 简易INI解析函数
function Read-Ini {
    param($Path)
    $ini = @{}
    $section = ""
    Get-Content $Path -Encoding UTF8 | ForEach-Object {
        $line = $_.Trim()
        if ($line -match '^\[(.*)\]$') {
            $section = $matches[1]
            $ini[$section] = @{}
        } elseif ($line -match '^(.*?)=(.*)$' -and $section) {
            $k = $matches[1].Trim()
            $v = $matches[2].Trim()
            $ini[$section][$k] = $v
        }
    }
    return $ini
}
$cfg = Read-Ini $iniFile

# 读取配置
$sevenZip = $cfg["ToolPath"]["sevenZipPath"]
$ebookConvert = $cfg["ToolPath"]["ebookConvertPath"]
$magickExe = $cfg["ToolPath"]["magickExePath"]
$imgExtsRaw = $cfg["Image"]["imgExtensions"]
$coverRaw = $cfg["CoverFilter"]["coverList"]
$defaultSel = $cfg["Rotate"]["defaultSelect"]
$waitSec = [int]$cfg["Rotate"]["timeoutSec"]
$supportExtRaw = $cfg["FileSupport"]["supportExts"]

$imgExts = $imgExtsRaw -split "," | ForEach-Object { $_.Trim() }
$blackList = $coverRaw -split "," | ForEach-Object { $_.Trim() }
$supportExts = $supportExtRaw -split "," | ForEach-Object { $_.Trim() }

# 自动创建 Processed 文件夹
$processedDir = Join-Path $PWD "Processed"
if (-not (Test-Path $processedDir)) {
    New-Item -ItemType Directory $processedDir | Out-Null
    Write-Host "已创建目录：$processedDir"
}

# 依赖校验
if (-not (Test-Path $sevenZip)) {
    Write-Host "[错误] 7z路径无效：$sevenZip" -ForegroundColor Red
    pause
    exit 1
}
if (-not (Test-Path $ebookConvert)) {
    Write-Host "[错误] ebook-convert路径无效：$ebookConvert" -ForegroundColor Red
    pause
    exit 1
}
$hasPdfImages = Get-Command pdfimages -ErrorAction SilentlyContinue
if (-not $hasPdfImages) {
    Write-Host "[警告] 未找到 pdfimages，PDF自动切换 pdftocairo 渲染模式" -ForegroundColor Yellow
}

# 变换选择 + 倒计时逻辑
Write-Host "===== 图像变换选择，等待 $waitSec 秒，超时自动使用默认【$defaultSel】 ====="
Write-Host "  1 : 向右顺时针旋转90°"
Write-Host "  2 : 向左逆时针旋转90°"
Write-Host "  3 : 180°旋转"
Write-Host "  4 : 水平左右镜像翻转（flop）"
Write-Host "  5 : 垂直上下镜像翻转（flip）"
$sel = $null
for ($t = $waitSec; $t -ge 0; $t--) {
    Write-Host "`r剩余 $t 秒，请输入序号：" -NoNewline
    if ([Console]::KeyAvailable) {
        $key = [Console]::ReadKey($true)
        $sel = $key.KeyChar.ToString()
        break
    }
    Start-Sleep -Milliseconds 1000
}
if (-not $sel) {
    $sel = $defaultSel
    Write-Host "`n超时，使用默认选项 $sel"
}

# 数组传参，解决magick参数分割问题
$magickArgs = @()
$tip = ""
if ($sel -eq "1") {
    $magickArgs = @("-rotate", "90")
    $tip = "向右顺时针旋转90°"
}
elseif ($sel -eq "2") {
    $magickArgs = @("-rotate", "270")
    $tip = "向左逆时针旋转90°"
}
elseif ($sel -eq "3") {
    $magickArgs = @("-rotate", "180")
    $tip = "180°旋转"
}
elseif ($sel -eq "4") {
    $magickArgs = @("-flop")
    $tip = "水平左右镜像翻转"
}
elseif ($sel -eq "5") {
    $magickArgs = @("-flip")
    $tip = "垂直上下镜像翻转"
}
else {
    Write-Host "无效输入，退出" -ForegroundColor Red
    pause
    exit 1
}
Write-Host "已选定操作：$tip`n" -ForegroundColor Green

# 清理文件名非法字符
function Clear-SafeFileName {
    param([string]$name)
    $badChars = '[<>:"/\|?*]'
    $name = $name -replace $badChars, "-"
    $name = $name -replace "：", "-"
    return $name
}

# Step1 修正文件名非法字符
Write-Host "==== Step1 清理文件名非法字符 ===="
Get-ChildItem -File | ForEach-Object {
    if ($supportExts -contains $_.Extension.ToLower()) {
        $safeName = Clear-SafeFileName $_.Name
        if ($safeName -ne $_.Name) {
            Rename-Item $_.FullName $safeName
        }
    }
}

$files = Get-ChildItem -File | Where-Object { $supportExts -contains $_.Extension.ToLower() }
if (-not $files) {
    Write-Host "目录没有找到支持的文件：$supportExtRaw" -ForegroundColor Yellow
    pause
    exit 0
}

$tmpSerial = 1
foreach ($f in $files) {
    $srcFile = $f.FullName
    $baseName = $f.BaseName
    $ext = $f.Extension
    $safeOutName = Clear-SafeFileName $baseName

    # 临时目录只用数字序号，无中文，避开Poppler编码bug
    $workDir = Join-Path $PWD ("tmp_{0:D4}" -f $tmpSerial)
    $tmpSerial += 1
    New-Item -ItemType Directory $workDir -Force | Out-Null

    Write-Host "`n==================== 处理：$($f.Name) ===================="
    $imgFolder = Join-Path $workDir "imgs"
    New-Item -ItemType Directory $imgFolder -Force | Out-Null

    $isEpub = $false
    $processFile = $srcFile
    if ($f.Extension -eq ".azw3") {
        Write-Host "[azw3] Calibre转换epub..."
        $tmpEpub = Join-Path $workDir "book.epub"
        & $ebookConvert $srcFile $tmpEpub
        if (-not (Test-Path $tmpEpub)) {
            Write-Host "[失败] azw3转换epub失败，跳过此书" -ForegroundColor Red
            Remove-Item $workDir -Recurse -Force
            continue
        }
        $processFile = $tmpEpub
        $isEpub = $true
    }
    elseif ($f.Extension -eq ".epub") {
        $isEpub = $true
    }

    if ($isEpub) {
        $zipTmp = Join-Path $workDir "book.zip"
        Copy-Item $processFile $zipTmp -Force
        & $sevenZip x $zipTmp -o"$imgFolder" -y | Out-Null
    }
    else {
        Write-Host "[PDF] 提取图片"
        $prefix = Join-Path $imgFolder "img"
        $pdfExtractOk = $false
        if ($hasPdfImages) {
            & pdfimages -all $srcFile $prefix
            $imgCount = @(Get-ChildItem $imgFolder -File).Count
            if ($imgCount -gt 0) {
                $pdfExtractOk = $true
            }
            else {
                Write-Host "[pdfimages 未抽到图片，降级 pdftocairo]" -ForegroundColor Yellow
            }
        }
        if (-not $pdfExtractOk) {
            & pdftocairo -jpeg $srcFile $prefix
        }
    }

    Write-Host "收集图片、过滤封面..."
    Get-ChildItem $imgFolder -Recurse -File | ForEach-Object {
        if ($imgExts -contains $_.Extension.ToLower()) {
            $dest = Join-Path $imgFolder $_.Name
            if ($_.FullName -ne $dest) {
                Copy-Item $_.FullName $dest -Force
            }
        }
    }
    Get-ChildItem $imgFolder -Directory | Remove-Item -Recurse -Force

    foreach ($bn in $blackList) {
        $c = Get-ChildItem $imgFolder -File -Filter $bn -ErrorAction SilentlyContinue
        if ($c) {
            Remove-Item $c.FullName -Force
            Write-Host "  删除封面: $bn"
        }
    }

    $pics = Get-ChildItem $imgFolder -File | Where-Object { $imgExts -contains $_.Extension.ToLower() } | Sort-Object Name
    if ($pics.Count -eq 0) {
        Write-Host "[警告] 此书没有提取到有效图片，跳过" -ForegroundColor Yellow
        Remove-Item $workDir -Recurse -Force
        continue
    }

    Write-Host "执行变换：$tip"
    foreach ($pic in $pics) {
        & $magickExe $pic.FullName @magickArgs $pic.FullName
    }

    $outPdf = Join-Path $PWD ($safeOutName + ".pdf")
    if (Test-Path $outPdf) { Remove-Item $outPdf -Force }
    $picPaths = $pics.FullName
    Write-Host "合成PDF：$outPdf"
    & $magickExe $picPaths $outPdf

    if (Test-Path $outPdf) {
        Write-Host "✅ 成功输出：$outPdf" -ForegroundColor Green
        # ✅ 成功：移动源文件到 Processed 文件夹
        $targetSrcPath = Join-Path $processedDir $f.Name
        if (-not (Test-Path $targetSrcPath)) {
            Move-Item $srcFile $processedDir
            Write-Host "✅ 源文件已移入 Processed 文件夹" -ForegroundColor Green
        } else {
            Write-Host "[提示] Processed 内存在同名文件，跳过移动" -ForegroundColor Yellow
        }
    }
    else {
        Write-Host "❌ PDF生成失败，源文件保留原地" -ForegroundColor Red
    }
    Remove-Item $workDir -Recurse -Force
}

Write-Host "`n===== 全部任务结束 =====" -ForegroundColor Cyan
pause
