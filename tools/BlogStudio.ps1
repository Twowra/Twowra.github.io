Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = 'Stop'
$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:PreviewProcess = $null
$script:ActiveRunner = $null
$script:PollTimer = $null

if (-not ([System.Management.Automation.PSTypeName]'BlogAsyncRunner').Type) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text;

public class BlogAsyncRunner {
    private Process _proc;
    private readonly ConcurrentQueue<string> _lines = new ConcurrentQueue<string>();
    private volatile bool _outDone = false;
    private volatile bool _errDone = false;
    public volatile bool IsRunning = false;
    public int ExitCode = -1;

    public void Start(string fileName, string arguments, string workingDirectory) {
        _outDone = false;
        _errDone = false;
        IsRunning = true;
        ExitCode = -1;

        var psi = new ProcessStartInfo {
            FileName = fileName,
            Arguments = arguments,
            WorkingDirectory = workingDirectory,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };

        _proc = new Process();
        _proc.StartInfo = psi;
        _proc.EnableRaisingEvents = true;
        _proc.OutputDataReceived += (s, e) => {
            if (e.Data == null) { _outDone = true; CheckFinish(); }
            else { _lines.Enqueue(e.Data); }
        };
        _proc.ErrorDataReceived += (s, e) => {
            if (e.Data == null) { _errDone = true; CheckFinish(); }
            else if (e.Data.Length > 0) { _lines.Enqueue("[ERR] " + e.Data); }
        };
        _proc.Exited += (s, e) => {
            try { ExitCode = _proc.ExitCode; } catch {}
            CheckFinish();
        };

        _proc.Start();
        _proc.BeginOutputReadLine();
        _proc.BeginErrorReadLine();
    }

    private void CheckFinish() {
        if (_proc != null && _proc.HasExited && _outDone && _errDone) {
            try { ExitCode = _proc.ExitCode; } catch {}
            IsRunning = false;
        }
    }

    public string[] DrainLines() {
        var list = new System.Collections.Generic.List<string>();
        string item;
        while (_lines.TryDequeue(out item)) {
            list.Add(item);
        }
        return list.ToArray();
    }
}
"@ -Language CSharp
}

function Resolve-GitExe {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = Join-Path $env:USERPROFILE 'Desktop\bloger\Git\cmd\git.exe'
    if (Test-Path $fallback) { return $fallback }
    return $null
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="大笨蛋的博客助手" Height="710" Width="1020" MinHeight="640" MinWidth="900"
        WindowStartupLocation="CenterScreen" Background="#F4F6FA" FontFamily="Microsoft YaHei UI" FontSize="13">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="Foreground" Value="#1E293B"/>
            <Setter Property="BorderBrush" Value="#CBD5E1"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="12,6"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Background" Value="#F1F5F9"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter Property="Background" Value="#E2E8F0"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#2563EB"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#1D4ED8"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Style.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="#1D4ED8"/>
                </Trigger>
                <Trigger Property="IsPressed" Value="True">
                    <Setter Property="Background" Value="#1E40AF"/>
                </Trigger>
            </Style.Triggers>
        </Style>
        <Style x:Key="CardBorder" TargetType="Border">
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="BorderBrush" Value="#E2E8F0"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="10"/>
            <Setter Property="Padding" Value="14"/>
        </Style>
        <Style TargetType="TextBox">
            <Setter Property="Padding" Value="8,6"/>
            <Setter Property="BorderBrush" Value="#CBD5E1"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Background" Value="#FFFFFF"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
        </Style>
        <Style TargetType="ComboBox">
            <Setter Property="Padding" Value="8,5"/>
            <Setter Property="Height" Value="32"/>
        </Style>
    </Window.Resources>

    <Grid Margin="16">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="145"/>
        </Grid.RowDefinitions>

        <!-- Header -->
        <Grid Grid.Row="0" Margin="0,0,0,12">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="大笨蛋的博客助手" FontSize="20" FontWeight="Bold" Foreground="#0F172A"/>
                <Border Background="#E0E7FF" CornerRadius="12" Padding="10,3" Margin="12,0,0,0" VerticalAlignment="Center">
                    <TextBlock x:Name="TxtStats" Text="加载中..." FontSize="12" Foreground="#1E40AF" FontWeight="SemiBold"/>
                </Border>
            </StackPanel>
            <StackPanel Grid.Column="1" Orientation="Horizontal">
                <Button x:Name="BtnRefresh" Content="刷新文章列表" Margin="0,0,8,0"/>
                <Button x:Name="BtnOpenRepo" Content="打开仓库目录"/>
            </StackPanel>
        </Grid>

        <!-- Main Tabs -->
        <TabControl Grid.Row="1" Background="Transparent" BorderThickness="0">
            <!-- Tab 1: 文章管理与图片排版 -->
            <TabItem Header="  文章管理 &amp; 图片排版  ">
                <Grid Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="1.15*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="1*"/>
                    </Grid.ColumnDefinitions>

                    <!-- Left: Post List -->
                    <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                        <Grid>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="*"/>
                                <RowDefinition Height="Auto"/>
                            </Grid.RowDefinitions>
                            <TextBlock Grid.Row="0" Text="已有文章（双击或点下方按钮编辑）" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                            <DataGrid x:Name="GridPosts" Grid.Row="1" AutoGenerateColumns="False" IsReadOnly="True"
                                      SelectionMode="Single" HeadersVisibility="Column" GridLinesVisibility="Horizontal"
                                      BorderBrush="#E2E8F0" BorderThickness="1" Background="#FFFFFF" RowHeight="32"
                                      HorizontalGridLinesBrush="#F1F5F9" CanUserAddRows="False">
                                <DataGrid.Columns>
                                    <DataGridTextColumn Header="状态" Binding="{Binding Status}" Width="56"/>
                                    <DataGridTextColumn Header="标题" Binding="{Binding Title}" Width="*"/>
                                    <DataGridTextColumn Header="分类" Binding="{Binding Category}" Width="82"/>
                                    <DataGridTextColumn Header="标签" Binding="{Binding Tags}" Width="110"/>
                                </DataGrid.Columns>
                            </DataGrid>
                            <WrapPanel Grid.Row="2" Margin="0,10,0,0">
                                <Button x:Name="BtnEditPost" Content="打开正文编辑" Style="{StaticResource PrimaryButton}" Margin="0,0,8,6"/>
                                <Button x:Name="BtnOpenPostDir" Content="打开文章目录" Margin="0,0,8,6"/>
                                <Button x:Name="BtnToggleDraft" Content="切换草稿/发布" Margin="0,0,0,6"/>
                            </WrapPanel>
                        </Grid>
                    </Border>

                    <!-- Right: New Post + Image Helper -->
                    <ScrollViewer Grid.Column="2" VerticalScrollBarVisibility="Auto">
                        <StackPanel>
                            <!-- Card: New Post -->
                            <Border Style="{StaticResource CardBorder}" Margin="0,0,0,12">
                                <StackPanel>
                                    <TextBlock Text="新建文章" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                                    <Grid>
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="72"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <Grid.RowDefinitions>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                        </Grid.RowDefinitions>
                                        <TextBlock Grid.Row="0" Grid.Column="0" Text="文章标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtNewTitle" Grid.Row="0" Grid.Column="1" Margin="0,0,0,8"/>

                                        <TextBlock Grid.Row="1" Grid.Column="0" Text="英文 Slug" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtNewSlug" Grid.Row="1" Grid.Column="1" Margin="0,0,0,8" ToolTip="仅限小写字母、数字和连字符，例如 my-anime-note"/>

                                        <TextBlock Grid.Row="2" Grid.Column="0" Text="文章分类" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <ComboBox x:Name="CmbNewCategory" Grid.Row="2" Grid.Column="1" Margin="0,0,0,8" SelectedIndex="0">
                                            <ComboBoxItem Content="动画漫谈"/>
                                            <ComboBoxItem Content="随笔"/>
                                        </ComboBox>

                                        <TextBlock Grid.Row="3" Grid.Column="0" Text="自定标签" VerticalAlignment="Center" Foreground="#475569"/>
                                        <TextBox x:Name="TxtNewTags" Grid.Row="3" Grid.Column="1" ToolTip="多个标签用英文或中文逗号隔开"/>
                                    </Grid>
                                    <Button x:Name="BtnCreatePost" Content="创建文章目录并打开编辑" Style="{StaticResource PrimaryButton}" Margin="0,12,0,0"/>
                                </StackPanel>
                            </Border>

                            <!-- Card: Image Helper -->
                            <Border Style="{StaticResource CardBorder}">
                                <StackPanel>
                                    <TextBlock Text="图片压缩与排版助手（自动清除定位隐私）" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                                    <TextBlock Text="先在左侧选中目标文章，再挑 1 或 2 张图片，自动压缩去 EXIF 后复制进文章目录并生成排版代码。" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" Margin="0,0,0,10"/>

                                    <Grid Margin="0,0,0,8">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <TextBox x:Name="TxtImgPaths" IsReadOnly="True" Foreground="#475569" Text="未选择图片..."/>
                                        <Button x:Name="BtnPickImgs" Grid.Column="1" Content="选择图片 (1~2张)" Margin="8,0,0,0"/>
                                    </Grid>

                                    <Grid Margin="0,0,0,8">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="72"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <Grid.RowDefinitions>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                        </Grid.RowDefinitions>
                                        <TextBlock Grid.Row="0" Grid.Column="0" Text="显示大小" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <ComboBox x:Name="CmbImgSize" Grid.Row="0" Grid.Column="1" Margin="0,0,0,8" SelectedIndex="2">
                                            <ComboBoxItem Content="单图居中 width: 40%" Tag="pct:40"/>
                                            <ComboBoxItem Content="单图居中 width: 50%" Tag="pct:50"/>
                                            <ComboBoxItem Content="单图居中 width: 60%（常用）" Tag="pct:60"/>
                                            <ComboBoxItem Content="单图居中 width: 70%" Tag="pct:70"/>
                                            <ComboBoxItem Content="单图居中 width: 80%" Tag="pct:80"/>
                                            <ComboBoxItem Content="figure 固定宽 300px" Tag="fig:300"/>
                                            <ComboBoxItem Content="figure 固定宽 400px" Tag="fig:400"/>
                                            <ComboBoxItem Content="双图并排 45% + 45%" Tag="row:45"/>
                                        </ComboBox>

                                        <TextBlock Grid.Row="1" Grid.Column="0" Text="图片说明" VerticalAlignment="Center" Foreground="#475569"/>
                                        <TextBox x:Name="TxtImgCaption" Grid.Row="1" Grid.Column="1" ToolTip="可选；双图时可用逗号隔开两张图的说明"/>
                                    </Grid>

                                    <CheckBox x:Name="ChkAppendImg" Content="同时直接追加到选中文章末尾" IsChecked="False" Margin="0,2,0,10" Foreground="#334155"/>
                                    <Button x:Name="BtnInsertImg" Content="压缩去隐私 + 复制排版代码" Style="{StaticResource PrimaryButton}"/>
                                </StackPanel>
                            </Border>
                        </StackPanel>
                    </ScrollViewer>
                </Grid>
            </TabItem>

            <!-- Tab 2: 从 Obsidian 导入 -->
            <TabItem Header="  从 Obsidian 导入  ">
                <Border Style="{StaticResource CardBorder}" Margin="0,10,0,0" VerticalAlignment="Top">
                    <StackPanel>
                        <TextBlock Text="将 Obsidian Markdown 笔记转换为博客 Page Bundle" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                        <TextBlock Text="会自动把 YAML 标题与标签转换为 Hugo 格式、复制相对路径图片并扫描/脱敏本机路径，原笔记不会被改动。" FontSize="12" Foreground="#64748B" Margin="0,0,0,14"/>

                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="90"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                            </Grid.RowDefinitions>

                            <TextBlock Grid.Row="0" Grid.Column="0" Text="笔记文件" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,10"/>
                            <TextBox x:Name="TxtObsPath" Grid.Row="0" Grid.Column="1" Margin="0,0,0,10" IsReadOnly="True"/>
                            <Button x:Name="BtnPickObs" Grid.Row="0" Grid.Column="2" Content="浏览笔记..." Margin="8,0,0,10"/>

                            <TextBlock Grid.Row="1" Grid.Column="0" Text="英文 Slug" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,10"/>
                            <TextBox x:Name="TxtObsSlug" Grid.Row="1" Grid.Column="1" Margin="0,0,0,10"/>

                            <TextBlock Grid.Row="2" Grid.Column="0" Text="文章分类" VerticalAlignment="Center" Foreground="#475569"/>
                            <ComboBox x:Name="CmbObsCategory" Grid.Row="2" Grid.Column="1" SelectedIndex="0">
                                <ComboBoxItem Content="动画漫谈"/>
                                <ComboBoxItem Content="随笔"/>
                            </ComboBox>
                        </Grid>

                        <StackPanel Orientation="Horizontal" Margin="0,14,0,14">
                            <CheckBox x:Name="ChkObsSanitize" Content="自动脱敏本机路径（隐藏用户目录等敏感信息）" IsChecked="True" Margin="0,0,20,0"/>
                            <CheckBox x:Name="ChkObsDraft" Content="先导入为草稿（确认无误再发布）" IsChecked="True"/>
                        </StackPanel>

                        <Button x:Name="BtnImportObs" Content="一键导入并脱敏" Style="{StaticResource PrimaryButton}" Width="180" HorizontalAlignment="Left"/>
                    </StackPanel>
                </Border>
            </TabItem>

            <!-- Tab 3: 预览、安全体检与发布 -->
            <TabItem Header="  预览、安全体检 &amp; 发布上线  ">
                <Grid Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>

                    <!-- Left: Preview & Security -->
                    <StackPanel Grid.Column="0">
                        <Border Style="{StaticResource CardBorder}" Margin="0,0,0,12">
                            <StackPanel>
                                <TextBlock Text="1. 本地实时预览" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                                <TextBlock Text="在本地启动 Hugo 开发服务器（含草稿），方便检查排版和图片大小。" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" Margin="0,0,0,12"/>
                                <WrapPanel>
                                    <Button x:Name="BtnStartPreview" Content="启动本地预览" Style="{StaticResource PrimaryButton}" Margin="0,0,8,6"/>
                                    <Button x:Name="BtnStopPreview" Content="停止预览" IsEnabled="False" Margin="0,0,8,6"/>
                                    <Button x:Name="BtnOpenBrowser" Content="打开浏览器" Margin="0,0,0,6"/>
                                </WrapPanel>
                            </StackPanel>
                        </Border>

                        <Border Style="{StaticResource CardBorder}">
                            <StackPanel>
                                <TextBlock Text="2. 发布前隐私与安全体检" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                                <TextBlock Text="扫描仓库中是否有本机路径、个人邮箱、密钥、内网 IP 及图片 GPS 定位信息。" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" Margin="0,0,0,12"/>
                                <Button x:Name="BtnSecurityCheck" Content="立即运行安全体检" HorizontalAlignment="Left"/>
                            </StackPanel>
                        </Border>
                    </StackPanel>

                    <!-- Right: Build & Publish -->
                    <Border Grid.Column="2" Style="{StaticResource CardBorder}" VerticalAlignment="Top">
                        <StackPanel>
                            <TextBlock Text="3. 一键构建并推送上线" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                            <TextBlock Text="自动依次执行：安全体检 → Hugo 构建压缩校验 → Git 提交并推送至 GitHub Pages。" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" Margin="0,0,0,12"/>

                            <TextBlock Text="本次提交说明" Foreground="#475569" Margin="0,0,0,6"/>
                            <TextBox x:Name="TxtCommitMsg" Text="update blog" Margin="0,0,0,14"/>

                            <StackPanel Orientation="Horizontal">
                                <Button x:Name="BtnDryRun" Content="仅校验与试构建 (不推送)" Margin="0,0,8,0"/>
                                <Button x:Name="BtnPublish" Content="安全校验 + 推送上线" Style="{StaticResource PrimaryButton}"/>
                            </StackPanel>
                        </StackPanel>
                    </Border>
                </Grid>
            </TabItem>
        </TabControl>

        <!-- Bottom Log Panel -->
        <Border Grid.Row="2" Style="{StaticResource CardBorder}" Margin="0,12,0,0" Padding="10">
            <Grid>
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                </Grid.RowDefinitions>
                <Grid Grid.Row="0" Margin="0,0,0,6">
                    <TextBlock Text="操作日志" FontSize="12" FontWeight="Bold" Foreground="#475569" VerticalAlignment="Center"/>
                    <Button x:Name="BtnClearLog" Content="清空" Padding="8,2" FontSize="11" HorizontalAlignment="Right"/>
                </Grid>
                <TextBox x:Name="TxtLog" Grid.Row="1" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                         FontFamily="Consolas" FontSize="12" Background="#F8FAFC" BorderBrush="#E2E8F0"
                         VerticalContentAlignment="Top" Padding="8"/>
            </Grid>
        </Border>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)

$ctrl = @{}
foreach ($name in @(
    'TxtStats', 'BtnRefresh', 'BtnOpenRepo', 'GridPosts', 'BtnEditPost', 'BtnOpenPostDir', 'BtnToggleDraft',
    'TxtNewTitle', 'TxtNewSlug', 'CmbNewCategory', 'TxtNewTags', 'BtnCreatePost',
    'TxtImgPaths', 'BtnPickImgs', 'CmbImgSize', 'TxtImgCaption', 'ChkAppendImg', 'BtnInsertImg',
    'TxtObsPath', 'BtnPickObs', 'TxtObsSlug', 'CmbObsCategory', 'ChkObsSanitize', 'ChkObsDraft', 'BtnImportObs',
    'BtnStartPreview', 'BtnStopPreview', 'BtnOpenBrowser', 'BtnSecurityCheck', 'TxtCommitMsg', 'BtnDryRun', 'BtnPublish',
    'BtnClearLog', 'TxtLog'
)) {
    $ctrl[$name] = $window.FindName($name)
}

function Write-Log {
    param([string]$Message)
    $ts = (Get-Date).ToString('HH:mm:ss')
    $ctrl['TxtLog'].AppendText("[$ts] $Message`r`n")
    $ctrl['TxtLog'].ScrollToEnd()
}

function Load-Posts {
    $postRoot = Join-Path $script:RepoRoot 'content\post'
    $list = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    $pubCount = 0
    $draftCount = 0

    Get-ChildItem -Path $postRoot | Sort-Object LastWriteTime -Descending | ForEach-Object {
        $mdFile = if ($_.PSIsContainer) { Join-Path $_.FullName 'index.md' } else { $_.FullName }
        if (-not (Test-Path $mdFile)) { return }
        $raw = [System.IO.File]::ReadAllText($mdFile, [System.Text.Encoding]::UTF8)

        $title = $_.BaseName
        $slug = $_.BaseName
        $cat = '-'
        $tags = ''
        $isDraft = $false

        if ($raw -match "(?m)^title\s*=\s*['""](.+?)['""]") { $title = $matches[1] }
        elseif ($raw -match "(?m)^title:\s*(.+)$") { $title = $matches[1].Trim().Trim('"').Trim("'") }

        if ($raw -match "(?m)^slug\s*=\s*['""](.+?)['""]") { $slug = $matches[1] }
        if ($raw -match "(?m)^draft\s*=\s*true") { $isDraft = $true }
        if ($raw -match "(?m)^categories\s*=\s*\[(.*?)\]") {
            $cat = ($matches[1] -replace "['""\s]", '')
        }
        if ($raw -match "(?m)^tags\s*=\s*\[(.*?)\]") {
            $tags = ($matches[1] -replace "['""]", '').Trim()
        }

        if ($isDraft) { $draftCount++ } else { $pubCount++ }
        $list.Add([PSCustomObject]@{
            Status   = if ($isDraft) { '草稿' } else { '已发' }
            IsDraft  = $isDraft
            Title    = $title
            Slug     = $slug
            Category = if ($cat) { $cat } else { '-' }
            Tags     = $tags
            FilePath = $mdFile
            DirPath  = if ($_.PSIsContainer) { $_.FullName } else { Split-Path -Parent $mdFile }
        })
    }

    $ctrl['GridPosts'].ItemsSource = $list
    $ctrl['TxtStats'].Text = "已发布 $pubCount 篇  |  草稿 $draftCount 篇"
}

function Convert-CleanImage {
    param([string]$SrcFile, [string]$DestDir)
    $ext = [System.IO.Path]::GetExtension($SrcFile).ToLowerInvariant()
    $base = [System.IO.Path]::GetFileNameWithoutExtension($SrcFile)
    $srcLen = (Get-Item -LiteralPath $SrcFile).Length

    if ($ext -eq '.webp') {
        $dstName = "$base.webp"
        $dstPath = Join-Path $DestDir $dstName
        Copy-Item -LiteralPath $SrcFile -Destination $dstPath -Force
        return $dstName
    }

    $img = [System.Drawing.Image]::FromFile($SrcFile)
    $w = $img.Width
    $h = $img.Height
    $maxW = 1920
    if ($w -gt $maxW) {
        $nw = $maxW
        $nh = [int][Math]::Round($h * ($maxW / $w))
    } else {
        $nw = $w
        $nh = $h
    }

    $useJpg = ($ext -in @('.jpg', '.jpeg')) -or ($srcLen -gt 512000)
    if ($useJpg) {
        $dstName = "$base.jpg"
        $dstPath = Join-Path $DestDir $dstName
        $bmp = New-Object System.Drawing.Bitmap($nw, $nh)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.Clear([System.Drawing.Color]::White)
        $g.DrawImage($img, 0, 0, $nw, $nh)
        $g.Dispose()
        $img.Dispose()
        $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
        $enc = New-Object System.Drawing.Imaging.EncoderParameters(1)
        $enc.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]85)
        $bmp.Save($dstPath, $codec, $enc)
        $bmp.Dispose()
        return $dstName
    } else {
        $dstName = "$base.png"
        $dstPath = Join-Path $DestDir $dstName
        $bmp = New-Object System.Drawing.Bitmap($nw, $nh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.DrawImage($img, 0, 0, $nw, $nh)
        $g.Dispose()
        $img.Dispose()
        $bmp.Save($dstPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        return $dstName
    }
}

$script:SelectedImageFiles = @()

$ctrl['BtnRefresh'].Add_Click({
    Load-Posts
    Write-Log "已刷新文章列表。"
})

$ctrl['BtnOpenRepo'].Add_Click({
    Start-Process explorer.exe $script:RepoRoot
})

$ctrl['BtnEditPost'].Add_Click({
    $sel = $ctrl['GridPosts'].SelectedItem
    if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧选中一篇文章。"); return }
    Start-Process $sel.FilePath
})

$ctrl['GridPosts'].Add_MouseDoubleClick({
    $sel = $ctrl['GridPosts'].SelectedItem
    if ($sel) { Start-Process $sel.FilePath }
})

$ctrl['BtnOpenPostDir'].Add_Click({
    $sel = $ctrl['GridPosts'].SelectedItem
    if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧选中一篇文章。"); return }
    Start-Process explorer.exe $sel.DirPath
})

$ctrl['BtnToggleDraft'].Add_Click({
    $sel = $ctrl['GridPosts'].SelectedItem
    if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧选中一篇文章。"); return }
    $raw = [System.IO.File]::ReadAllText($sel.FilePath, [System.Text.Encoding]::UTF8)
    if ($sel.IsDraft) {
        $raw = [regex]::Replace($raw, '(?m)^draft\s*=\s*true', 'draft = false', 1)
        Write-Log "已将《$($sel.Title)》设为【已发布】。"
    } else {
        $raw = [regex]::Replace($raw, '(?m)^draft\s*=\s*false', 'draft = true', 1)
        Write-Log "已将《$($sel.Title)》设为【草稿】。"
    }
    [System.IO.File]::WriteAllText($sel.FilePath, $raw, (New-Object System.Text.UTF8Encoding($false)))
    Load-Posts
})

$ctrl['BtnCreatePost'].Add_Click({
    $title = $ctrl['TxtNewTitle'].Text.Trim()
    $slug = $ctrl['TxtNewSlug'].Text.Trim().ToLowerInvariant()
    if (-not $title -or $slug -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
        [System.Windows.MessageBox]::Show("请填写文章标题，并填写只含小写字母/数字/连字符的英文 Slug（如 anime-review）。")
        return
    }
    $cat = $ctrl['CmbNewCategory'].SelectedItem.Content.ToString()
    $tagsRaw = $ctrl['TxtNewTags'].Text
    $tags = @($tagsRaw -split '[,，]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    $scriptPath = Join-Path $script:RepoRoot 'scripts\new-post.ps1'
    try {
        if ($tags.Count -gt 0) {
            & $scriptPath -Slug $slug -Title $title -Category $cat -Tags $tags -Open
        } else {
            & $scriptPath -Slug $slug -Title $title -Category $cat -Open
        }
        Write-Log "已新建草稿《$title》（slug: $slug）并打开编辑。"
        $ctrl['TxtNewTitle'].Clear()
        $ctrl['TxtNewSlug'].Clear()
        $ctrl['TxtNewTags'].Clear()
        Load-Posts
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "新建失败：$($_.Exception.Message)"
    }
})

$ctrl['BtnPickImgs'].Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Multiselect = $true
    $dlg.Filter = "图片文件|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
    $dlg.Title = "选择 1 或 2 张要插入文章的图片"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        if ($dlg.FileNames.Count -gt 2) {
            [System.Windows.MessageBox]::Show("一次最多选择 2 张图片（用于单图或双图并排）。")
            return
        }
        $script:SelectedImageFiles = @($dlg.FileNames)
        $ctrl['TxtImgPaths'].Text = ($script:SelectedImageFiles | ForEach-Object { Split-Path -Leaf $_ }) -join ', '
        if ($script:SelectedImageFiles.Count -eq 2) {
            $ctrl['CmbImgSize'].SelectedIndex = 7
        }
    }
})

$ctrl['BtnInsertImg'].Add_Click({
    $sel = $ctrl['GridPosts'].SelectedItem
    if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧列表选中目标文章。"); return }
    if ($script:SelectedImageFiles.Count -eq 0) { [System.Windows.MessageBox]::Show("请先选择图片文件。"); return }

    $modeTag = $ctrl['CmbImgSize'].SelectedItem.Tag.ToString()
    $caps = @($ctrl['TxtImgCaption'].Text -split '[,，]' | ForEach-Object { $_.Trim() })
    $copiedNames = @()
    foreach ($f in $script:SelectedImageFiles) {
        $copiedNames += (Convert-CleanImage -SrcFile $f -DestDir $sel.DirPath)
    }

    $snippet = ""
    if ($copiedNames.Count -eq 2 -or $modeTag.StartsWith('row:')) {
        if ($copiedNames.Count -lt 2) {
            [System.Windows.MessageBox]::Show("双图并排模式请选择 2 张图片。")
            return
        }
        $c1 = if ($caps.Count -ge 1 -and $caps[0]) { $caps[0] } else { '配图1' }
        $c2 = if ($caps.Count -ge 2 -and $caps[1]) { $caps[1] } else { '配图2' }
        $snippet = @"
<div class="img-row">
  <img src="$($copiedNames[0])" alt="$c1" title="$c1" style="width: 45%;">
  <img src="$($copiedNames[1])" alt="$c2" title="$c2" style="width: 45%;">
</div>
"@
    } elseif ($modeTag.StartsWith('fig:')) {
        $px = $modeTag.Split(':')[1]
        $c1 = if ($caps.Count -ge 1 -and $caps[0]) { $caps[0] } else { '配图' }
        $snippet = "{{< figure src=`"$($copiedNames[0])`" title=`"$c1`" width=`"$px`" >}}"
    } else {
        $pct = $modeTag.Split(':')[1]
        $c1 = if ($caps.Count -ge 1 -and $caps[0]) { $caps[0] } else { '配图' }
        $snippet = @"
<p class="no-indent" style="text-align: center;">
  <img src="$($copiedNames[0])" alt="$c1" title="$c1" style="width: $pct%;">
</p>
"@
    }

    [System.Windows.Clipboard]::SetText($snippet)
    Write-Log "图片已压缩去 EXIF 并存入 $($sel.Slug) 目录，排版代码已复制到剪贴板。"

    if ($ctrl['ChkAppendImg'].IsChecked) {
        [System.IO.File]::AppendAllText($sel.FilePath, "`r`n$snippet`r`n", (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已将图片排版代码追加到《$($sel.Title)》末尾。"
    }
})

$ctrl['BtnPickObs'].Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $obDir = Join-Path $env:USERPROFILE 'Desktop\记事\ob'
    if (Test-Path $obDir) { $dlg.InitialDirectory = $obDir }
    $dlg.Filter = "Markdown 笔记|*.md"
    $dlg.Title = "选择 Obsidian 笔记文件"
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $ctrl['TxtObsPath'].Text = $dlg.FileName
    }
})

$ctrl['BtnImportObs'].Add_Click({
    $src = $ctrl['TxtObsPath'].Text.Trim()
    $slug = $ctrl['TxtObsSlug'].Text.Trim().ToLowerInvariant()
    if (-not $src -or -not (Test-Path $src)) {
        [System.Windows.MessageBox]::Show("请先选择 Obsidian 笔记文件。")
        return
    }
    if ($slug -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
        [System.Windows.MessageBox]::Show("请填写只含小写字母/数字/连字符的英文 Slug。")
        return
    }
    $cat = $ctrl['CmbObsCategory'].SelectedItem.Content.ToString()
    $scriptPath = Join-Path $script:RepoRoot 'scripts\import-obsidian.ps1'

    $params = @{ SourcePath = $src; Slug = $slug; Category = $cat }
    if ($ctrl['ChkObsDraft'].IsChecked) { $params['Draft'] = $true }
    if ($ctrl['ChkObsSanitize'].IsChecked) { $params['SanitizePaths'] = $true }

    try {
        $out = & $scriptPath @params 2>&1 | Out-String
        if ($out) { Write-Log $out.Trim() }
        Write-Log "Obsidian 笔记导入完成：$slug"
        Load-Posts
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "导入失败：$($_.Exception.Message)"
    }
})

$ctrl['BtnStartPreview'].Add_Click({
    try {
        if ($script:PreviewProcess -and -not $script:PreviewProcess.HasExited) {
            Write-Log "本地预览已在运行中：http://localhost:1313/"
            return
        }
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = 'hugo'
        $psi.Arguments = 'server -D --disableFastRender'
        $psi.WorkingDirectory = $script:RepoRoot
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $script:PreviewProcess = [System.Diagnostics.Process]::Start($psi)
        $ctrl['BtnStartPreview'].IsEnabled = $false
        $ctrl['BtnStopPreview'].IsEnabled = $true
        Write-Log "本地预览服务已启动：http://localhost:1313/（关闭助手时会自动停止）"
    } catch {
        Write-Log "启动预览失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show("启动本地预览失败：$($_.Exception.Message)", "错误", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error)
    }
})

$ctrl['BtnStopPreview'].Add_Click({
    try {
        if ($script:PreviewProcess -and -not $script:PreviewProcess.HasExited) {
            $script:PreviewProcess.Kill()
            $script:PreviewProcess = $null
        }
        $ctrl['BtnStartPreview'].IsEnabled = $true
        $ctrl['BtnStopPreview'].IsEnabled = $false
        Write-Log "本地预览服务已停止。"
    } catch {
        Write-Log "停止预览出错：$($_.Exception.Message)"
    }
})

$ctrl['BtnOpenBrowser'].Add_Click({
    Start-Process "http://localhost:1313/"
})

function Set-ActionButtonsEnabled {
    param([bool]$Enabled, [string]$ActiveText = '')
    $ctrl['BtnSecurityCheck'].IsEnabled = $Enabled
    $ctrl['BtnDryRun'].IsEnabled = $Enabled
    $ctrl['BtnPublish'].IsEnabled = $Enabled
    if ($Enabled) {
        $ctrl['BtnSecurityCheck'].Content = "立即运行安全体检"
        $ctrl['BtnDryRun'].Content = "仅校验与试构建 (不推送)"
        $ctrl['BtnPublish'].Content = "安全校验 + 推送上线"
    } elseif ($ActiveText) {
        $ctrl['BtnPublish'].Content = $ActiveText
    }
}

function Start-AsyncPowerShellTask {
    param(
        [string]$ScriptPath,
        [string[]]$ScriptArgs,
        [string]$StartBanner,
        [string]$BusyLabel,
        [string]$SuccessPopup,
        [string]$FailPrefix
    )
    if ($script:ActiveRunner -and $script:ActiveRunner.IsRunning) {
        [System.Windows.MessageBox]::Show("当前有任务正在执行中，请稍候完成。", "提示", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information)
        return
    }

    Write-Log $StartBanner
    Set-ActionButtonsEnabled -Enabled $false -ActiveText $BusyLabel

    $argParts = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $ScriptArgs
    $argLine = ($argParts | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '

    $runner = New-Object BlogAsyncRunner
    $runner.Start('powershell.exe', $argLine, $script:RepoRoot)
    $script:ActiveRunner = $runner

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(150)
    $script:PollTimer = $timer

    $timer.Add_Tick({
        try {
            $lines = $script:ActiveRunner.DrainLines()
            foreach ($line in $lines) {
                if (-not [string]::IsNullOrWhiteSpace($line)) {
                    Write-Log $line
                }
            }
            if (-not $script:ActiveRunner.IsRunning) {
                $script:PollTimer.Stop()
                $rest = $script:ActiveRunner.DrainLines()
                foreach ($line in $rest) {
                    if (-not [string]::IsNullOrWhiteSpace($line)) {
                        Write-Log $line
                    }
                }
                $code = $script:ActiveRunner.ExitCode
                Set-ActionButtonsEnabled -Enabled $true
                Load-Posts
                Write-Log "任务结束，退出码：$code"
                if ($code -eq 0) {
                    if ($SuccessPopup) {
                        [System.Windows.MessageBox]::Show($SuccessPopup, "执行成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
                    }
                } else {
                    [System.Windows.MessageBox]::Show("${FailPrefix}（退出码：$code），请查看下方操作日志。", "执行失败", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
                }
            }
        } catch {
            if ($script:PollTimer) { $script:PollTimer.Stop() }
            Set-ActionButtonsEnabled -Enabled $true
            Write-Log "监听执行异常：$($_.Exception.Message)"
        }
    }.GetNewClosure())

    $timer.Start()
}

$ctrl['BtnSecurityCheck'].Add_Click({
    try {
        $secScript = Join-Path $script:RepoRoot 'scripts\security-check.ps1'
        Start-AsyncPowerShellTask `
            -ScriptPath $secScript `
            -ScriptArgs @() `
            -StartBanner "开始运行发布前安全与隐私体检..." `
            -BusyLabel "体检中..." `
            -SuccessPopup "安全体检通过：未发现路径、邮箱、密钥或图片 GPS 定位泄露！" `
            -FailPrefix "安全体检发现风险"
    } catch {
        Set-ActionButtonsEnabled -Enabled $true
        Write-Log "安全体检启动失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
    }
})

function Run-PublishFlow {
    param([bool]$IsDryRun)
    try {
        $pubScript = Join-Path $script:RepoRoot 'scripts\publish.ps1'
        $msg = $ctrl['TxtCommitMsg'].Text.Trim()
        if (-not $msg) { $msg = 'update blog' }

        $sArgs = @('-Message', $msg)
        if ($IsDryRun) { $sArgs += '-DryRun' }

        Start-AsyncPowerShellTask `
            -ScriptPath $pubScript `
            -ScriptArgs $sArgs `
            -StartBanner $(if ($IsDryRun) { "开始执行安全体检与试构建..." } else { "开始执行安全体检、构建并推送上线..." }) `
            -BusyLabel $(if ($IsDryRun) { "试构建中..." } else { "推送中..." }) `
            -SuccessPopup $(if ($IsDryRun) { "安全体检与试构建全部通过！你可以点击「安全校验 + 推送上线」发布。" } else { "推送成功！GitHub Actions 将在约 1 分钟内完成部署上线。" }) `
            -FailPrefix $(if ($IsDryRun) { "试构建或安全体检未通过" } else { "推送上线失败" })
    } catch {
        Set-ActionButtonsEnabled -Enabled $true
        Write-Log "启动发布流程失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
    }
}

$ctrl['BtnDryRun'].Add_Click({ Run-PublishFlow -IsDryRun $true })
$ctrl['BtnPublish'].Add_Click({
    $confirm = [System.Windows.MessageBox]::Show("确认完成安全体检、构建并将改动推送到线上博客吗？", "确认推送上线", [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Question)
    if ($confirm -eq [System.Windows.MessageBoxResult]::Yes) {
        Run-PublishFlow -IsDryRun $false
    }
})

$ctrl['BtnClearLog'].Add_Click({ $ctrl['TxtLog'].Clear() })

$window.Add_Closing({
    if ($script:PreviewProcess -and -not $script:PreviewProcess.HasExited) {
        try { $script:PreviewProcess.Kill() } catch {}
    }
})

Load-Posts
$gitExe = Resolve-GitExe
Write-Log ("博客助手已就绪。" + $(if ($gitExe) { "检测到 Git：$gitExe" } else { "提示：未检测到 Git。" }))
$window.ShowDialog() | Out-Null
