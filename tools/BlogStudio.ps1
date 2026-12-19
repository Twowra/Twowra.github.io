Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = 'Stop'
$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:PreviewProcess = $null
$script:TaskState = @{
    Runner       = $null
    Timer        = $null
    SuccessPopup = ''
    FailPrefix   = ''
}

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
        Title="大笨蛋的博客助手" Height="720" Width="1140" MinHeight="640" MinWidth="980"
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
        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#FEF2F2"/>
            <Setter Property="Foreground" Value="#B91C1C"/>
            <Setter Property="BorderBrush" Value="#FCA5A5"/>
            <Style.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="#FEE2E2"/>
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
                <Button x:Name="BtnRefresh" Content="刷新全部状态" Margin="0,0,8,0"/>
                <Button x:Name="BtnOpenRepo" Content="打开仓库目录"/>
            </StackPanel>
        </Grid>

        <!-- Main Tabs -->
        <TabControl x:Name="MainTabs" Grid.Row="1" Background="Transparent" BorderThickness="0">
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
                                    <DataGridTextColumn Header="分类" Binding="{Binding Category}" Width="88"/>
                                    <DataGridTextColumn Header="标签" Binding="{Binding Tags}" Width="115"/>
                                </DataGrid.Columns>
                            </DataGrid>
                            <WrapPanel Grid.Row="2" Margin="0,10,0,0">
                                <Button x:Name="BtnEditPost" Content="打开正文编辑" Style="{StaticResource PrimaryButton}" Margin="0,0,8,6"/>
                                <Button x:Name="BtnOpenPostDir" Content="打开文章目录" Margin="0,0,8,6"/>
                                <Button x:Name="BtnToggleDraft" Content="切换草稿/发布" Margin="0,0,0,6"/>
                            </WrapPanel>
                            <StackPanel Grid.Row="3" Orientation="Horizontal" Margin="0,4,0,0">
                                <TextBlock Text="修改选中文章分类为：" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,8,0"/>
                                <ComboBox x:Name="CmbChangePostCat" Width="140" Margin="0,0,8,0"/>
                                <Button x:Name="BtnApplyPostCat" Content="应用分类"/>
                            </StackPanel>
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
                                        <ComboBox x:Name="CmbNewCategory" Grid.Row="2" Grid.Column="1" Margin="0,0,0,8"/>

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
                            <ComboBox x:Name="CmbObsCategory" Grid.Row="2" Grid.Column="1"/>
                        </Grid>

                        <StackPanel Orientation="Horizontal" Margin="0,14,0,14">
                            <CheckBox x:Name="ChkObsSanitize" Content="自动脱敏本机路径（隐藏用户目录等敏感信息）" IsChecked="True" Margin="0,0,20,0"/>
                            <CheckBox x:Name="ChkObsDraft" Content="先导入为草稿（确认无误再发布）" IsChecked="True"/>
                        </StackPanel>

                        <Button x:Name="BtnImportObs" Content="一键导入并脱敏" Style="{StaticResource PrimaryButton}" Width="180" HorizontalAlignment="Left"/>
                    </StackPanel>
                </Border>
            </TabItem>

            <!-- Tab 3: 预览、安全体检与发布（3 列：新增第 3 列待推送改动提醒） -->
            <TabItem Header="  预览、安全体检 &amp; 发布上线  ">
                <Grid Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="1*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="1*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="1.25*"/>
                    </Grid.ColumnDefinitions>

                    <!-- Column 1: Preview & Security -->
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

                    <!-- Column 2: Build & Publish -->
                    <Border Grid.Column="2" Style="{StaticResource CardBorder}" VerticalAlignment="Top">
                        <StackPanel>
                            <TextBlock Text="3. 一键构建并推送上线" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                            <TextBlock Text="自动依次执行：安全体检 → Hugo 构建压缩校验 → Git 提交并推送至 GitHub Pages。" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" Margin="0,0,0,12"/>

                            <TextBlock Text="本次提交说明" Foreground="#475569" Margin="0,0,0,6"/>
                            <TextBox x:Name="TxtCommitMsg" Text="update blog" Margin="0,0,0,14"/>

                            <WrapPanel>
                                <Button x:Name="BtnDryRun" Content="仅校验与试构建 (不推送)" Margin="0,0,8,8"/>
                                <Button x:Name="BtnPublish" Content="安全校验 + 推送上线" Style="{StaticResource PrimaryButton}" Margin="0,0,0,8"/>
                            </WrapPanel>
                        </StackPanel>
                    </Border>

                    <!-- Column 3: Pending Git Changes -->
                    <Border Grid.Column="4" Style="{StaticResource CardBorder}">
                        <Grid>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="*"/>
                            </Grid.RowDefinitions>
                            <Grid Grid.Row="0" Margin="0,0,0,6">
                                <TextBlock Text="4. 待推送改动提醒" FontSize="14" FontWeight="Bold" Foreground="#0F172A" VerticalAlignment="Center"/>
                                <Button x:Name="BtnRefreshChanges" Content="刷新改动" Padding="10,4" FontSize="12" HorizontalAlignment="Right"/>
                            </Grid>
                            <TextBlock x:Name="TxtChangesSummary" Grid.Row="1" Text="正在检测工作区改动..." FontSize="12" Foreground="#64748B" Margin="0,0,0,8" TextWrapping="Wrap"/>
                            <DataGrid x:Name="GridChanges" Grid.Row="2" AutoGenerateColumns="False" IsReadOnly="True"
                                      SelectionMode="Single" HeadersVisibility="Column" GridLinesVisibility="Horizontal"
                                      BorderBrush="#E2E8F0" BorderThickness="1" Background="#FFFFFF" RowHeight="28"
                                      HorizontalGridLinesBrush="#F1F5F9" CanUserAddRows="False"
                                      ToolTip="双击某一行可在下方日志查看改动摘要">
                                <DataGrid.Columns>
                                    <DataGridTextColumn Header="类型" Binding="{Binding Action}" Width="54"/>
                                    <DataGridTextColumn Header="归属" Binding="{Binding Area}" Width="66"/>
                                    <DataGridTextColumn Header="文件路径" Binding="{Binding Path}" Width="*"/>
                                </DataGrid.Columns>
                            </DataGrid>
                        </Grid>
                    </Border>
                </Grid>
            </TabItem>

            <!-- Tab 4: 分类管理 -->
            <TabItem Header="  分类管理  ">
                <Grid Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="1.25*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="1*"/>
                    </Grid.ColumnDefinitions>

                    <!-- Left: Existing Categories -->
                    <Border Grid.Column="0" Style="{StaticResource CardBorder}">
                        <Grid>
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="*"/>
                                <RowDefinition Height="Auto"/>
                            </Grid.RowDefinitions>
                            <TextBlock Grid.Row="0" Text="已有文章分类（创建或删除后会自动同步到全站与下拉框）" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                            <DataGrid x:Name="GridCategories" Grid.Row="1" AutoGenerateColumns="False" IsReadOnly="True"
                                      SelectionMode="Single" HeadersVisibility="Column" GridLinesVisibility="Horizontal"
                                      BorderBrush="#E2E8F0" BorderThickness="1" Background="#FFFFFF" RowHeight="32"
                                      HorizontalGridLinesBrush="#F1F5F9" CanUserAddRows="False">
                                <DataGrid.Columns>
                                    <DataGridTextColumn Header="分类名称" Binding="{Binding Name}" Width="96"/>
                                    <DataGridTextColumn Header="英文 Slug" Binding="{Binding Slug}" Width="90"/>
                                    <DataGridTextColumn Header="颜色" Binding="{Binding Color}" Width="76"/>
                                    <DataGridTextColumn Header="文章数" Binding="{Binding PostCount}" Width="58"/>
                                    <DataGridTextColumn Header="简介" Binding="{Binding Description}" Width="*"/>
                                </DataGrid.Columns>
                            </DataGrid>
                            <StackPanel Grid.Row="2" Orientation="Horizontal" Margin="0,10,0,0">
                                <Button x:Name="BtnDeleteCategory" Content="删除选中分类" Style="{StaticResource DangerButton}"/>
                                <TextBlock Text="说明：仅删除分类定义与胶囊配色；含 0 篇文章的分类不会出现在网站首页。" FontSize="12" Foreground="#64748B" VerticalAlignment="Center" Margin="12,0,0,0"/>
                            </StackPanel>
                        </Grid>
                    </Border>

                    <!-- Right: Create New Category -->
                    <Border Grid.Column="2" Style="{StaticResource CardBorder}" VerticalAlignment="Top">
                        <StackPanel>
                            <TextBlock Text="新建自定义分类" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="78"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>

                                <TextBlock Grid.Row="0" Grid.Column="0" Text="分类名称" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                <TextBox x:Name="TxtCatName" Grid.Row="0" Grid.Column="1" Margin="0,0,0,8" ToolTip="例如：读书笔记、游戏杂谈"/>

                                <TextBlock Grid.Row="1" Grid.Column="0" Text="英文 Slug" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                <TextBox x:Name="TxtCatSlug" Grid.Row="1" Grid.Column="1" Margin="0,0,0,8" ToolTip="用于 URL 路径，例如 reading、games"/>

                                <TextBlock Grid.Row="2" Grid.Column="0" Text="推荐配色" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                <ComboBox x:Name="CmbCatColorPreset" Grid.Row="2" Grid.Column="1" Margin="0,0,0,8" SelectedIndex="0">
                                    <ComboBoxItem Content="雾霾蓝 (#5b7a9d)" Tag="#5b7a9d"/>
                                    <ComboBoxItem Content="灰青 (#4f8a8b)" Tag="#4f8a8b"/>
                                    <ComboBoxItem Content="暖陶 (#9a7b6f)" Tag="#9a7b6f"/>
                                    <ComboBoxItem Content="烟紫 (#7c6f9f)" Tag="#7c6f9f"/>
                                    <ComboBoxItem Content="鼠尾草绿 (#6b8e72)" Tag="#6b8e72"/>
                                    <ComboBoxItem Content="焦糖棕 (#b08968)" Tag="#b08968"/>
                                </ComboBox>

                                <TextBlock Grid.Row="3" Grid.Column="0" Text="色值 Hex" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                <TextBox x:Name="TxtCatColor" Grid.Row="3" Grid.Column="1" Margin="0,0,0,8" Text="#5b7a9d"/>

                                <TextBlock Grid.Row="4" Grid.Column="0" Text="分类简介" VerticalAlignment="Center" Foreground="#475569"/>
                                <TextBox x:Name="TxtCatDesc" Grid.Row="4" Grid.Column="1" ToolTip="可选的一句话描述"/>
                            </Grid>
                            <Button x:Name="BtnCreateCategory" Content="创建分类" Style="{StaticResource PrimaryButton}" Margin="0,14,0,0"/>
                        </StackPanel>
                    </Border>
                </Grid>
            </TabItem>

            <!-- Tab 5: 页面编辑（主页/归档/搜索/友链/关于） -->
            <TabItem Header="  页面编辑  ">
                <Grid Margin="0,10,0,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="185"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>

                    <!-- Left: Page Selector -->
                    <Border Grid.Column="0" Style="{StaticResource CardBorder}" Padding="10">
                        <StackPanel>
                            <TextBlock Text="导航页面" FontSize="14" FontWeight="Bold" Foreground="#0F172A" Margin="4,0,0,10"/>
                            <ListBox x:Name="LstPages" SelectedIndex="0" BorderThickness="0" Background="Transparent" FontSize="13">
                                <ListBox.ItemContainerStyle>
                                    <Style TargetType="ListBoxItem">
                                        <Setter Property="Padding" Value="10,9"/>
                                        <Setter Property="Margin" Value="0,0,0,4"/>
                                        <Setter Property="Cursor" Value="Hand"/>
                                    </Style>
                                </ListBox.ItemContainerStyle>
                                <ListBoxItem Content="主页（欢迎语与站点）"/>
                                <ListBoxItem Content="归档（菜单与标题）"/>
                                <ListBoxItem Content="搜索（菜单与标题）"/>
                                <ListBoxItem Content="友链（可视化增删）"/>
                                <ListBoxItem Content="关于（正文与简介）"/>
                            </ListBox>
                        </StackPanel>
                    </Border>

                    <!-- Right: Switchable Editors -->
                    <Grid Grid.Column="2">
                        <!-- Panel 0: 主页 & 站点信息 -->
                        <Border x:Name="PnlPageHome" Style="{StaticResource CardBorder}" Visibility="Visible">
                            <ScrollViewer VerticalScrollBarVisibility="Auto">
                                <StackPanel>
                                    <TextBlock Text="主页与站点基础信息" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                                    <Grid>
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="96"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="96"/>
                                            <ColumnDefinition Width="110"/>
                                        </Grid.ColumnDefinitions>
                                        <Grid.RowDefinitions>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                        </Grid.RowDefinitions>

                                        <TextBlock Grid.Row="0" Grid.Column="0" Text="博客标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtSiteTitle" Grid.Row="0" Grid.Column="1" Margin="0,0,12,8"/>
                                        <TextBlock Grid.Row="0" Grid.Column="2" Text="头像表情" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtSiteEmoji" Grid.Row="0" Grid.Column="3" Margin="0,0,0,8"/>

                                        <TextBlock Grid.Row="1" Grid.Column="0" Text="侧栏副标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtSiteSubtitle" Grid.Row="1" Grid.Column="1" Grid.ColumnSpan="3" Margin="0,0,0,8"/>

                                        <TextBlock Grid.Row="2" Grid.Column="0" Text="页脚文字" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtFooterText" Grid.Row="2" Grid.Column="1" Margin="0,0,12,8"/>
                                        <TextBlock Grid.Row="2" Grid.Column="2" Text="每页文章数" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtPagerSize" Grid.Row="2" Grid.Column="3" Margin="0,0,0,8"/>

                                        <TextBlock Grid.Row="3" Grid.Column="0" Text="菜单名称" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,8"/>
                                        <TextBox x:Name="TxtHomeMenuName" Grid.Row="3" Grid.Column="1" Margin="0,0,12,8"/>
                                        <Button x:Name="BtnChangeAvatar" Grid.Row="3" Grid.Column="2" Grid.ColumnSpan="2" Content="更换站点头像（自动压缩）" Margin="0,0,0,8"/>
                                    </Grid>

                                    <TextBlock Text="主页欢迎语（支持 Markdown）" Foreground="#475569" Margin="0,6,0,6"/>
                                    <TextBox x:Name="TxtHomeBody" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto"
                                             VerticalContentAlignment="Top" Height="150" FontFamily="Consolas" Padding="10"/>

                                    <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                                        <Button x:Name="BtnSaveHome" Content="保存主页与站点设置" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                                        <Button x:Name="BtnOpenHomeFile" Content="打开 _index.md" Margin="0,0,8,0"/>
                                        <Button x:Name="BtnOpenHugoToml" Content="打开 hugo.toml"/>
                                    </StackPanel>
                                </StackPanel>
                            </ScrollViewer>
                        </Border>

                        <!-- Panel 1: 归档 -->
                        <Border x:Name="PnlPageArchives" Style="{StaticResource CardBorder}" Visibility="Collapsed" VerticalAlignment="Top">
                            <StackPanel>
                                <TextBlock Text="归档页设置" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                                <TextBlock Text="归档页会自动按年份汇总你发布的所有文章，这里可调整标题、菜单排序与是否显示。" FontSize="12" Foreground="#64748B" Margin="0,0,0,14"/>
                                <Grid MaxWidth="420" HorizontalAlignment="Left">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="96"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                    </Grid.RowDefinitions>
                                    <TextBlock Grid.Row="0" Grid.Column="0" Text="页面标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,10"/>
                                    <TextBox x:Name="TxtArchTitle" Grid.Row="0" Grid.Column="1" Width="280" Margin="0,0,0,10"/>
                                    <TextBlock Grid.Row="1" Grid.Column="0" Text="菜单排序权重" VerticalAlignment="Center" Foreground="#475569"/>
                                    <TextBox x:Name="TxtArchWeight" Grid.Row="1" Grid.Column="1" Width="280" ToolTip="数字越小越靠前，如 -70"/>
                                </Grid>
                                <CheckBox x:Name="ChkArchInMenu" Content="在左侧导航栏显示「归档」" IsChecked="True" Margin="0,12,0,16"/>
                                <StackPanel Orientation="Horizontal">
                                    <Button x:Name="BtnSaveArchives" Content="保存归档页设置" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                                    <Button x:Name="BtnOpenArchFile" Content="打开原文件"/>
                                </StackPanel>
                            </StackPanel>
                        </Border>

                        <!-- Panel 2: 搜索 -->
                        <Border x:Name="PnlPageSearch" Style="{StaticResource CardBorder}" Visibility="Collapsed" VerticalAlignment="Top">
                            <StackPanel>
                                <TextBlock Text="搜索页设置" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,6"/>
                                <TextBlock Text="搜索页的 HTML 与 JSON 索引输出配置会自动保留，这里可调整标题、排序与是否显示在左侧菜单。" FontSize="12" Foreground="#64748B" Margin="0,0,0,14"/>
                                <Grid MaxWidth="420" HorizontalAlignment="Left">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="96"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                    </Grid.RowDefinitions>
                                    <TextBlock Grid.Row="0" Grid.Column="0" Text="页面标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,10"/>
                                    <TextBox x:Name="TxtSearchTitle" Grid.Row="0" Grid.Column="1" Width="280" Margin="0,0,0,10"/>
                                    <TextBlock Grid.Row="1" Grid.Column="0" Text="菜单排序权重" VerticalAlignment="Center" Foreground="#475569"/>
                                    <TextBox x:Name="TxtSearchWeight" Grid.Row="1" Grid.Column="1" Width="280" ToolTip="数字越小越靠前，如 -60"/>
                                </Grid>
                                <CheckBox x:Name="ChkSearchInMenu" Content="在左侧导航栏显示「搜索」" IsChecked="True" Margin="0,12,0,16"/>
                                <StackPanel Orientation="Horizontal">
                                    <Button x:Name="BtnSaveSearch" Content="保存搜索页设置" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                                    <Button x:Name="BtnOpenSearchFile" Content="打开原文件"/>
                                </StackPanel>
                            </StackPanel>
                        </Border>

                        <!-- Panel 3: 友链 -->
                        <Border x:Name="PnlPageLinks" Style="{StaticResource CardBorder}" Visibility="Collapsed">
                            <Grid>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="*"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>

                                <TextBlock Grid.Row="0" Text="友链管理（可视化增删、排序与本地头像压缩）" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,8"/>

                                <StackPanel Grid.Row="1" Orientation="Horizontal" Margin="0,0,0,8">
                                    <TextBlock Text="标题" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,6,0"/>
                                    <TextBox x:Name="TxtLinksTitle" Width="100" Margin="0,0,12,0"/>
                                    <TextBlock Text="权重" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,6,0"/>
                                    <TextBox x:Name="TxtLinksWeight" Width="64" Margin="0,0,12,0"/>
                                    <CheckBox x:Name="ChkLinksInMenu" Content="显示在左侧菜单" IsChecked="True" VerticalAlignment="Center" Margin="0,0,12,0"/>
                                    <CheckBox x:Name="ChkLinksComments" Content="开启评论" IsChecked="False" VerticalAlignment="Center"/>
                                </StackPanel>

                                <DataGrid x:Name="GridLinks" Grid.Row="2" AutoGenerateColumns="False" IsReadOnly="True"
                                          SelectionMode="Single" HeadersVisibility="Column" GridLinesVisibility="Horizontal"
                                          BorderBrush="#E2E8F0" BorderThickness="1" Background="#FFFFFF" RowHeight="28"
                                          HorizontalGridLinesBrush="#F1F5F9" CanUserAddRows="False">
                                    <DataGrid.Columns>
                                        <DataGridTextColumn Header="站点名称" Binding="{Binding Title}" Width="140"/>
                                        <DataGridTextColumn Header="网址" Binding="{Binding Website}" Width="190"/>
                                        <DataGridTextColumn Header="图标" Binding="{Binding Image}" Width="90"/>
                                        <DataGridTextColumn Header="简介" Binding="{Binding Description}" Width="*"/>
                                    </DataGrid.Columns>
                                </DataGrid>

                                <StackPanel Grid.Row="3" Orientation="Horizontal" Margin="0,8,0,8">
                                    <Button x:Name="BtnLinkUp" Content="上移" Margin="0,0,6,0"/>
                                    <Button x:Name="BtnLinkDown" Content="下移" Margin="0,0,6,0"/>
                                    <Button x:Name="BtnLinkDel" Content="删除选中友链" Style="{StaticResource DangerButton}"/>
                                </StackPanel>

                                <Border Grid.Row="4" Background="#F8FAFC" BorderBrush="#E2E8F0" BorderThickness="1" CornerRadius="8" Padding="10" Margin="0,0,0,10">
                                    <Grid>
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="64"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="64"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Grid.RowDefinitions>
                                            <RowDefinition Height="Auto"/>
                                            <RowDefinition Height="Auto"/>
                                        </Grid.RowDefinitions>
                                        <TextBlock Grid.Row="0" Grid.Column="0" Text="名称" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,6"/>
                                        <TextBox x:Name="TxtLinkName" Grid.Row="0" Grid.Column="1" Margin="0,0,10,6"/>
                                        <TextBlock Grid.Row="0" Grid.Column="2" Text="网址" VerticalAlignment="Center" Foreground="#475569" Margin="0,0,0,6"/>
                                        <TextBox x:Name="TxtLinkUrl" Grid.Row="0" Grid.Column="3" Margin="0,0,10,6" ToolTip="https://..."/>
                                        <Button x:Name="BtnLinkAdd" Grid.Row="0" Grid.Column="4" Grid.RowSpan="2" Content="添加到列表" VerticalAlignment="Center" Padding="12,14"/>

                                        <TextBlock Grid.Row="1" Grid.Column="0" Text="简介" VerticalAlignment="Center" Foreground="#475569"/>
                                        <TextBox x:Name="TxtLinkDesc" Grid.Row="1" Grid.Column="1" Margin="0,0,10,0"/>
                                        <TextBlock Grid.Row="1" Grid.Column="2" Text="图标" VerticalAlignment="Center" Foreground="#475569"/>
                                        <Grid Grid.Row="1" Grid.Column="3" Margin="0,0,10,0">
                                            <Grid.ColumnDefinitions>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="Auto"/>
                                            </Grid.ColumnDefinitions>
                                            <TextBox x:Name="TxtLinkImg" ToolTip="可选：留空、填外链或点右侧选本地图片"/>
                                            <Button x:Name="BtnPickLinkImg" Grid.Column="1" Content="选图" Margin="6,0,0,0" Padding="8,4"/>
                                        </Grid>
                                    </Grid>
                                </Border>

                                <StackPanel Grid.Row="5" Orientation="Horizontal">
                                    <Button x:Name="BtnSaveLinks" Content="保存友链页" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                                    <Button x:Name="BtnOpenLinksFile" Content="打开原文件"/>
                                </StackPanel>
                            </Grid>
                        </Border>

                        <!-- Panel 4: 关于 -->
                        <Border x:Name="PnlPageAbout" Style="{StaticResource CardBorder}" Visibility="Collapsed">
                            <Grid>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="*"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>
                                <TextBlock Grid.Row="0" Text="关于页编辑（支持 Markdown）" FontSize="15" FontWeight="Bold" Foreground="#0F172A" Margin="0,0,0,10"/>
                                <Grid Grid.Row="1" Margin="0,0,0,8">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="68"/>
                                        <ColumnDefinition Width="150"/>
                                        <ColumnDefinition Width="68"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="68"/>
                                        <ColumnDefinition Width="70"/>
                                    </Grid.ColumnDefinitions>
                                    <TextBlock Grid.Column="0" Text="页面标题" VerticalAlignment="Center" Foreground="#475569"/>
                                    <TextBox x:Name="TxtAboutTitle" Grid.Column="1" Margin="0,0,10,0"/>
                                    <TextBlock Grid.Column="2" Text="页面简介" VerticalAlignment="Center" Foreground="#475569"/>
                                    <TextBox x:Name="TxtAboutDesc" Grid.Column="3" Margin="0,0,10,0"/>
                                    <TextBlock Grid.Column="4" Text="排序权重" VerticalAlignment="Center" Foreground="#475569"/>
                                    <TextBox x:Name="TxtAboutWeight" Grid.Column="5"/>
                                </Grid>
                                <CheckBox x:Name="ChkAboutInMenu" Grid.Row="2" Content="在左侧导航栏显示「关于」" IsChecked="True" Margin="0,0,0,8"/>
                                <TextBox x:Name="TxtAboutBody" Grid.Row="3" AcceptsReturn="True" TextWrapping="Wrap"
                                         VerticalScrollBarVisibility="Auto" VerticalContentAlignment="Top"
                                         FontFamily="Consolas" Padding="10"/>
                                <StackPanel Grid.Row="4" Orientation="Horizontal" Margin="0,10,0,0">
                                    <Button x:Name="BtnSaveAbout" Content="保存关于页" Style="{StaticResource PrimaryButton}" Margin="0,0,8,0"/>
                                    <Button x:Name="BtnOpenAboutFile" Content="打开原文件"/>
                                </StackPanel>
                            </Grid>
                        </Border>
                    </Grid>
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
    'MainTabs', 'TxtStats', 'BtnRefresh', 'BtnOpenRepo', 'GridPosts', 'BtnEditPost', 'BtnOpenPostDir', 'BtnToggleDraft',
    'CmbChangePostCat', 'BtnApplyPostCat',
    'TxtNewTitle', 'TxtNewSlug', 'CmbNewCategory', 'TxtNewTags', 'BtnCreatePost',
    'TxtImgPaths', 'BtnPickImgs', 'CmbImgSize', 'TxtImgCaption', 'ChkAppendImg', 'BtnInsertImg',
    'TxtObsPath', 'BtnPickObs', 'TxtObsSlug', 'CmbObsCategory', 'ChkObsSanitize', 'ChkObsDraft', 'BtnImportObs',
    'BtnStartPreview', 'BtnStopPreview', 'BtnOpenBrowser', 'BtnSecurityCheck', 'TxtCommitMsg', 'BtnDryRun', 'BtnPublish',
    'BtnRefreshChanges', 'TxtChangesSummary', 'GridChanges',
    'GridCategories', 'BtnDeleteCategory', 'TxtCatName', 'TxtCatSlug', 'CmbCatColorPreset', 'TxtCatColor', 'TxtCatDesc', 'BtnCreateCategory',
    'LstPages', 'PnlPageHome', 'PnlPageArchives', 'PnlPageSearch', 'PnlPageLinks', 'PnlPageAbout',
    'TxtSiteTitle', 'TxtSiteEmoji', 'TxtSiteSubtitle', 'TxtFooterText', 'TxtPagerSize', 'TxtHomeMenuName', 'BtnChangeAvatar', 'TxtHomeBody', 'BtnSaveHome', 'BtnOpenHomeFile', 'BtnOpenHugoToml',
    'TxtArchTitle', 'TxtArchWeight', 'ChkArchInMenu', 'BtnSaveArchives', 'BtnOpenArchFile',
    'TxtSearchTitle', 'TxtSearchWeight', 'ChkSearchInMenu', 'BtnSaveSearch', 'BtnOpenSearchFile',
    'TxtLinksTitle', 'TxtLinksWeight', 'ChkLinksInMenu', 'ChkLinksComments', 'GridLinks', 'BtnLinkUp', 'BtnLinkDown', 'BtnLinkDel',
    'TxtLinkName', 'TxtLinkUrl', 'TxtLinkDesc', 'TxtLinkImg', 'BtnPickLinkImg', 'BtnLinkAdd', 'BtnSaveLinks', 'BtnOpenLinksFile',
    'TxtAboutTitle', 'TxtAboutDesc', 'TxtAboutWeight', 'ChkAboutInMenu', 'TxtAboutBody', 'BtnSaveAbout', 'BtnOpenAboutFile',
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

    if (Test-Path $postRoot) {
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
    }

    $ctrl['GridPosts'].ItemsSource = $list
    $ctrl['TxtStats'].Text = "已发布 $pubCount 篇  |  草稿 $draftCount 篇"
}

function Load-Categories {
    $catRoot = Join-Path $script:RepoRoot 'content\categories'
    $list = New-Object System.Collections.ObjectModel.ObservableCollection[object]

    # Count post references per category
    $catCounts = @{}
    $postRoot = Join-Path $script:RepoRoot 'content\post'
    if (Test-Path $postRoot) {
        Get-ChildItem -Path $postRoot | ForEach-Object {
            $mdFile = if ($_.PSIsContainer) { Join-Path $_.FullName 'index.md' } else { $_.FullName }
            if (-not (Test-Path $mdFile)) { return }
            $raw = [System.IO.File]::ReadAllText($mdFile, [System.Text.Encoding]::UTF8)
            if ($raw -match "(?m)^categories\s*=\s*\[(.*?)\]") {
                foreach ($c in ($matches[1] -split ',')) {
                    $clean = $c.Trim().Trim("'").Trim('"')
                    if ($clean) {
                        if (-not $catCounts.ContainsKey($clean)) { $catCounts[$clean] = 0 }
                        $catCounts[$clean]++
                    }
                }
            }
        }
    }

    $names = New-Object System.Collections.Generic.List[string]
    if (Test-Path $catRoot) {
        Get-ChildItem -Path $catRoot -Directory | Sort-Object Name | ForEach-Object {
            $idx = Join-Path $_.FullName '_index.md'
            $cName = $_.Name
            $cSlug = $_.Name
            $cColor = '#5b7a9d'
            $cDesc = ''
            if (Test-Path $idx) {
                $raw = [System.IO.File]::ReadAllText($idx, [System.Text.Encoding]::UTF8)
                if ($raw -match '(?m)^title:\s*(.+)$') { $cName = $matches[1].Trim().Trim('"').Trim("'") }
                if ($raw -match '(?m)^slug:\s*(.+)$') { $cSlug = $matches[1].Trim().Trim('"').Trim("'") }
                if ($raw -match '(?m)^\s+background:\s*(.+)$') { $cColor = $matches[1].Trim().Trim('"').Trim("'") }
                if ($raw -match '(?m)^description:\s*(.+)$') { $cDesc = $matches[1].Trim().Trim('"').Trim("'") }
            }
            $cnt = if ($catCounts.ContainsKey($cName)) { $catCounts[$cName] } else { 0 }
            $names.Add($cName)
            $list.Add([PSCustomObject]@{
                Name        = $cName
                Slug        = $cSlug
                Color       = $cColor
                PostCount   = $cnt
                Description = $cDesc
                DirPath     = $_.FullName
            })
        }
    }

    $ctrl['GridCategories'].ItemsSource = $list

    $dropdownItems = if ($names.Count -gt 0) { @($names) } else { @('动画漫谈', '随笔') }
    foreach ($cmbName in @('CmbNewCategory', 'CmbObsCategory', 'CmbChangePostCat')) {
        $cmb = $ctrl[$cmbName]
        $prev = if ($cmb.SelectedItem) { $cmb.SelectedItem.ToString() } else { '' }
        $cmb.Items.Clear()
        foreach ($n in $dropdownItems) { [void]$cmb.Items.Add($n) }
        if ($prev -and $cmb.Items.Contains($prev)) {
            $cmb.SelectedItem = $prev
        } elseif ($cmb.Items.Count -gt 0) {
            $cmb.SelectedIndex = 0
        }
    }
}

function Get-ChangeAreaLabel {
    param([string]$RelPath)
    $p = $RelPath.Replace('\', '/').TrimStart('"').TrimEnd('"')
    if ($p -like 'content/post/*') { return '文章' }
    if ($p -like 'content/categories/*') { return '分类' }
    if ($p -like 'content/page/*' -or $p -eq 'content/_index.md') { return '页面' }
    if ($p -like 'assets/scss/*' -or $p -like 'layouts/*' -or $p -like 'assets/img/*') { return '样式/模板' }
    if ($p -eq 'hugo.toml' -or $p -like '.github/*' -or $p -eq '.gitignore') { return '站点配置' }
    if ($p -like 'scripts/*' -or $p -like 'tools/*' -or $p -eq '打开博客助手.bat') { return '工具脚本' }
    return '其他'
}

function Load-GitChanges {
    $list = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    $gitExe = Resolve-GitExe
    if (-not $gitExe) {
        $ctrl['TxtChangesSummary'].Text = "未检测到 Git，无法获取改动清单。"
        $ctrl['GridChanges'].ItemsSource = $list
        return
    }

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $rawLines = & $gitExe -C $script:RepoRoot -c core.quotepath=false status --porcelain 2>&1 | ForEach-Object { "$_" }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }

    if ($exitCode -ne 0) {
        $ctrl['TxtChangesSummary'].Text = "读取 Git 状态失败（退出码 $exitCode）。"
        $ctrl['GridChanges'].ItemsSource = $list
        return
    }

    $addCnt = 0; $modCnt = 0; $delCnt = 0
    foreach ($line in $rawLines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.Length -lt 4) { continue }
        $xy = $line.Substring(0, 2)
        $path = $line.Substring(3).Trim().Trim('"')
        $action = '修改'
        if ($xy -eq '??' -or $xy.Contains('A')) { $action = '新增'; $addCnt++ }
        elseif ($xy.Contains('D')) { $action = '删除'; $delCnt++ }
        elseif ($xy.Contains('R')) { $action = '重命名'; $modCnt++ }
        else { $action = '修改'; $modCnt++ }

        $list.Add([PSCustomObject]@{
            Action = $action
            Area   = (Get-ChangeAreaLabel -RelPath $path)
            Path   = $path
        })
    }

    $ctrl['GridChanges'].ItemsSource = $list
    if ($list.Count -eq 0) {
        $ctrl['TxtChangesSummary'].Text = "工作区干净，当前没有未推送的改动。"
    } else {
        $ctrl['TxtChangesSummary'].Text = "共有 $($list.Count) 处待推送改动（新增 $addCnt / 修改 $modCnt / 删除 $delCnt）。"
    }
}

$script:LinksCollection = New-Object System.Collections.ObjectModel.ObservableCollection[object]
$script:AboutDateCache = '2026-09-08'
$script:ArchivesDateCache = '2026-09-08'

function Load-Pages {
    # 1. hugo.toml
    $hugoPath = Join-Path $script:RepoRoot 'hugo.toml'
    if (Test-Path $hugoPath) {
        $toml = [System.IO.File]::ReadAllText($hugoPath, [System.Text.Encoding]::UTF8)
        if ($toml -match "(?m)^title\s*=\s*['""](.*?)['""]") { $ctrl['TxtSiteTitle'].Text = $matches[1] }
        if ($toml -match "(?m)^emoji\s*=\s*['""](.*?)['""]") { $ctrl['TxtSiteEmoji'].Text = $matches[1] }
        if ($toml -match "(?m)^subtitle\s*=\s*['""](.*?)['""]") { $ctrl['TxtSiteSubtitle'].Text = $matches[1] }
        if ($toml -match "(?m)^customText\s*=\s*['""](.*?)['""]") { $ctrl['TxtFooterText'].Text = $matches[1] }
        if ($toml -match "(?m)^pagerSize\s*=\s*(\d+)") { $ctrl['TxtPagerSize'].Text = $matches[1] }
    }

    # 2. content/_index.md
    $homePath = Join-Path $script:RepoRoot 'content\_index.md'
    if (Test-Path $homePath) {
        $raw = [System.IO.File]::ReadAllText($homePath, [System.Text.Encoding]::UTF8)
        if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---\r?\n?(.*)$') {
            $fm = $matches[1]; $body = $matches[2].TrimStart("`r", "`n")
            if ($fm -match '(?m)^\s+name:\s*(.+?)\s*$') { $ctrl['TxtHomeMenuName'].Text = $matches[1].Trim().Trim('"').Trim("'") }
            $ctrl['TxtHomeBody'].Text = $body
        } else {
            $ctrl['TxtHomeBody'].Text = $raw
        }
    }

    # 3. archives
    $archPath = Join-Path $script:RepoRoot 'content\page\archives\index.md'
    if (Test-Path $archPath) {
        $raw = [System.IO.File]::ReadAllText($archPath, [System.Text.Encoding]::UTF8)
        if ($raw -match '(?m)^title:\s*(.+?)\s*$') { $ctrl['TxtArchTitle'].Text = $matches[1].Trim().Trim('"').Trim("'") }
        if ($raw -match '(?m)^date:\s*(.+?)\s*$') { $script:ArchivesDateCache = $matches[1].Trim().Trim('"').Trim("'") }
        if ($raw -match '(?m)^\s+weight:\s*(-?\d+)') { $ctrl['TxtArchWeight'].Text = $matches[1] }
        $ctrl['ChkArchInMenu'].IsChecked = ($raw -match '(?m)^menu:')
    }

    # 4. search
    $searchPath = Join-Path $script:RepoRoot 'content\page\search\index.md'
    if (Test-Path $searchPath) {
        $raw = [System.IO.File]::ReadAllText($searchPath, [System.Text.Encoding]::UTF8)
        if ($raw -match '(?m)^title:\s*(.+?)\s*$') { $ctrl['TxtSearchTitle'].Text = $matches[1].Trim().Trim('"').Trim("'") }
        if ($raw -match '(?m)^\s+weight:\s*(-?\d+)') { $ctrl['TxtSearchWeight'].Text = $matches[1] }
        $ctrl['ChkSearchInMenu'].IsChecked = ($raw -match '(?m)^menu:')
    }

    # 5. links
    $script:LinksCollection = New-Object System.Collections.ObjectModel.ObservableCollection[object]
    $linksPath = Join-Path $script:RepoRoot 'content\page\links\index.md'
    if (Test-Path $linksPath) {
        $raw = [System.IO.File]::ReadAllText($linksPath, [System.Text.Encoding]::UTF8)
        if ($raw -match '(?m)^title:\s*(.+?)\s*$') { $ctrl['TxtLinksTitle'].Text = $matches[1].Trim().Trim('"').Trim("'") }
        if ($raw -match '(?m)^\s+weight:\s*(-?\d+)') { $ctrl['TxtLinksWeight'].Text = $matches[1] }
        $ctrl['ChkLinksInMenu'].IsChecked = ($raw -match '(?m)^menu:')
        $ctrl['ChkLinksComments'].IsChecked = ($raw -match '(?m)^comments:\s*true')

        if ($raw -match '(?s)\r?\nlinks:\s*\r?\n(.*?)(?=\r?\n(?:menu|comments|---)\b|\z)') {
            $block = $matches[1]
            $cur = $null
            foreach ($line in ($block -split '\r?\n')) {
                if ($line -match '^\s*-\s*title:\s*(.*)$') {
                    if ($cur) { $script:LinksCollection.Add($cur) }
                    $cur = [PSCustomObject]@{ Title = $matches[1].Trim().Trim('"').Trim("'"); Description = ''; Website = ''; Image = '' }
                } elseif ($cur -and $line -match '^\s+description:\s*(.*)$') {
                    $cur.Description = $matches[1].Trim().Trim('"').Trim("'")
                } elseif ($cur -and $line -match '^\s+website:\s*(.*)$') {
                    $cur.Website = $matches[1].Trim().Trim('"').Trim("'")
                } elseif ($cur -and $line -match '^\s+image:\s*(.*)$') {
                    $cur.Image = $matches[1].Trim().Trim('"').Trim("'")
                }
            }
            if ($cur) { $script:LinksCollection.Add($cur) }
        }
    }
    $ctrl['GridLinks'].ItemsSource = $script:LinksCollection

    # 6. about
    $aboutPath = Join-Path $script:RepoRoot 'content\page\about\index.md'
    if (Test-Path $aboutPath) {
        $raw = [System.IO.File]::ReadAllText($aboutPath, [System.Text.Encoding]::UTF8)
        if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---\r?\n?(.*)$') {
            $fm = $matches[1]; $body = $matches[2].TrimStart("`r", "`n")
            if ($fm -match '(?m)^title:\s*(.+?)\s*$') { $ctrl['TxtAboutTitle'].Text = $matches[1].Trim().Trim('"').Trim("'") }
            if ($fm -match '(?m)^description:\s*(.+?)\s*$') { $ctrl['TxtAboutDesc'].Text = $matches[1].Trim().Trim('"').Trim("'") }
            if ($fm -match '(?m)^date:\s*(.+?)\s*$') { $script:AboutDateCache = $matches[1].Trim().Trim('"').Trim("'") }
            if ($fm -match '(?m)^\s+weight:\s*(-?\d+)') { $ctrl['TxtAboutWeight'].Text = $matches[1] }
            $ctrl['ChkAboutInMenu'].IsChecked = ($fm -match '(?m)^menu:')
            $ctrl['TxtAboutBody'].Text = $body
        }
    }
}

function Refresh-All {
    Load-Posts
    Load-Categories
    Load-Pages
    Load-GitChanges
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
    try {
        Refresh-All
        Write-Log "已刷新文章、分类与待推送改动清单。"
    } catch {
        Write-Log "刷新失败：$($_.Exception.Message)"
    }
})

$ctrl['BtnOpenRepo'].Add_Click({
    Start-Process explorer.exe $script:RepoRoot
})

$ctrl['MainTabs'].Add_SelectionChanged({
    if ($ctrl['MainTabs'].SelectedIndex -eq 2) {
        try { Load-GitChanges } catch {}
    }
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
    try {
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
        Refresh-All
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
    }
})

$ctrl['BtnApplyPostCat'].Add_Click({
    try {
        $sel = $ctrl['GridPosts'].SelectedItem
        if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧选中一篇文章。"); return }
        $newCat = if ($ctrl['CmbChangePostCat'].SelectedItem) { $ctrl['CmbChangePostCat'].SelectedItem.ToString() } else { '' }
        if (-not $newCat) { [System.Windows.MessageBox]::Show("请先在「分类管理」创建一个分类。"); return }

        $raw = [System.IO.File]::ReadAllText($sel.FilePath, [System.Text.Encoding]::UTF8)
        $safeCat = $newCat.Replace("'", "''")
        if ($raw -match '(?m)^categories\s*=') {
            $raw = [regex]::Replace($raw, '(?m)^categories\s*=\s*\[.*?\]', "categories = ['$safeCat']", 1)
        } else {
            $raw = [regex]::Replace($raw, '(?s)\A(\+\+\+\r?\n.*?)(\r?\n\+\+\+)', "`$1`r`ncategories = ['$safeCat']`$2", 1)
        }
        [System.IO.File]::WriteAllText($sel.FilePath, $raw, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已将《$($sel.Title)》的分类改为【$newCat】。"
        Refresh-All
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "修改分类失败：$($_.Exception.Message)"
    }
})

$ctrl['BtnCreatePost'].Add_Click({
    $title = $ctrl['TxtNewTitle'].Text.Trim()
    $slug = $ctrl['TxtNewSlug'].Text.Trim().ToLowerInvariant()
    if (-not $title -or $slug -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
        [System.Windows.MessageBox]::Show("请填写文章标题，并填写只含小写字母/数字/连字符的英文 Slug（如 anime-review）。")
        return
    }
    $cat = if ($ctrl['CmbNewCategory'].SelectedItem) { $ctrl['CmbNewCategory'].SelectedItem.ToString() } else { '动画漫谈' }
    $tagsRaw = $ctrl['TxtNewTags'].Text
    $tags = @($tagsRaw -split '[,，]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    $scriptPath = Join-Path $script:RepoRoot 'scripts\new-post.ps1'
    try {
        if ($tags.Count -gt 0) {
            & $scriptPath -Slug $slug -Title $title -Category $cat -Tags $tags -Open
        } else {
            & $scriptPath -Slug $slug -Title $title -Category $cat -Open
        }
        Write-Log "已新建草稿《$title》（slug: $slug，分类: $cat）并打开编辑。"
        $ctrl['TxtNewTitle'].Clear()
        $ctrl['TxtNewSlug'].Clear()
        $ctrl['TxtNewTags'].Clear()
        Refresh-All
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
    try {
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
        Load-GitChanges
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "插入图片失败：$($_.Exception.Message)"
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
    $cat = if ($ctrl['CmbObsCategory'].SelectedItem) { $ctrl['CmbObsCategory'].SelectedItem.ToString() } else { '动画漫谈' }
    $scriptPath = Join-Path $script:RepoRoot 'scripts\import-obsidian.ps1'

    $params = @{ SourcePath = $src; Slug = $slug; Category = $cat }
    if ($ctrl['ChkObsDraft'].IsChecked) { $params['Draft'] = $true }
    if ($ctrl['ChkObsSanitize'].IsChecked) { $params['SanitizePaths'] = $true }

    try {
        $out = & $scriptPath @params 2>&1 | Out-String
        if ($out) { Write-Log $out.Trim() }
        Write-Log "Obsidian 笔记导入完成：$slug"
        Refresh-All
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "导入失败：$($_.Exception.Message)"
    }
})

# Tab 4: Category management
$ctrl['CmbCatColorPreset'].Add_SelectionChanged({
    $item = $ctrl['CmbCatColorPreset'].SelectedItem
    if ($item -and $item.Tag -and $ctrl['TxtCatColor']) {
        $ctrl['TxtCatColor'].Text = $item.Tag.ToString()
    }
})

$ctrl['BtnCreateCategory'].Add_Click({
    try {
        $cName = $ctrl['TxtCatName'].Text.Trim()
        $cSlug = $ctrl['TxtCatSlug'].Text.Trim().ToLowerInvariant()
        $cColor = $ctrl['TxtCatColor'].Text.Trim()
        $cDesc = $ctrl['TxtCatDesc'].Text.Trim()

        if (-not $cName -or $cName -match '[\\/:*?"<>|]') {
            [System.Windows.MessageBox]::Show("请填写有效的分类名称（不能包含文件路径非法字符）。")
            return
        }
        if ($cSlug -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') {
            [System.Windows.MessageBox]::Show("请填写只含小写字母/数字/连字符的英文 Slug（如 reading、games）。")
            return
        }
        if ($cColor -notmatch '^#[0-9A-Fa-f]{6}$') {
            [System.Windows.MessageBox]::Show("颜色请填写 6 位十六进制色值，例如 #5b7a9d。")
            return
        }

        $catDir = Join-Path $script:RepoRoot ("content\categories\" + $cName)
        $catFile = Join-Path $catDir "_index.md"
        if (Test-Path $catFile) {
            [System.Windows.MessageBox]::Show("分类「$cName」已存在。")
            return
        }
        New-Item -ItemType Directory -Force -Path $catDir | Out-Null

        $safeName = $cName.Replace('"', '\"')
        $safeDesc = $cDesc.Replace('"', '\"')
        $content = @"
---
title: "$safeName"
slug: "$cSlug"
description: "$safeDesc"
style:
    background: "$cColor"
    color: "#fff"
---
"@
        [System.IO.File]::WriteAllText($catFile, $content, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已创建分类【$cName】（slug: $cSlug，颜色: $cColor）。"
        $ctrl['TxtCatName'].Clear()
        $ctrl['TxtCatSlug'].Clear()
        $ctrl['TxtCatDesc'].Clear()
        Refresh-All
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "创建分类失败：$($_.Exception.Message)"
    }
})

$ctrl['BtnDeleteCategory'].Add_Click({
    try {
        $sel = $ctrl['GridCategories'].SelectedItem
        if (-not $sel) { [System.Windows.MessageBox]::Show("请先在左侧选中要删除的分类。"); return }

        $warnMsg = if ($sel.PostCount -gt 0) {
            "分类「$($sel.Name)」当前还有 $($sel.PostCount) 篇文章引用它。删除分类只会移除分类目录配色定义（不会删除文章），确认删除吗？"
        } else {
            "确认删除分类「$($sel.Name)」吗？"
        }
        $ans = [System.Windows.MessageBox]::Show($warnMsg, "确认删除分类", [System.Windows.MessageBoxButton]::YesNo, [System.Windows.MessageBoxImage]::Warning)
        if ($ans -ne [System.Windows.MessageBoxResult]::Yes) { return }

        if (Test-Path $sel.DirPath) {
            Remove-Item -Path $sel.DirPath -Recurse -Force
        }
        Write-Log "已删除分类【$($sel.Name)】。"
        Refresh-All
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message)
        Write-Log "删除分类失败：$($_.Exception.Message)"
    }
})

# Tab 3: Preview, Security, Publish, Changes
$ctrl['BtnRefreshChanges'].Add_Click({
    try {
        Load-GitChanges
        Write-Log "已刷新待推送改动清单。"
    } catch {
        Write-Log "刷新改动失败：$($_.Exception.Message)"
    }
})

$ctrl['GridChanges'].Add_MouseDoubleClick({
    try {
        $sel = $ctrl['GridChanges'].SelectedItem
        if (-not $sel) { return }
        if ($sel.Action -eq '新增') {
            Write-Log "待推送新增文件：$($sel.Path)（归属：$($sel.Area)）"
            return
        }
        $gitExe = Resolve-GitExe
        if (-not $gitExe) { return }
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $diffStat = & $gitExe -C $script:RepoRoot -c core.quotepath=false diff --stat -- $sel.Path 2>&1 | Out-String
        $ErrorActionPreference = $prevEap
        if ($diffStat.Trim()) {
            Write-Log "改动明细 [$($sel.Path)]:`r`n$($diffStat.Trim())"
        } else {
            Write-Log "改动 [$($sel.Action)]：$($sel.Path)"
        }
    } catch {
        Write-Log "查看改动详情出错：$($_.Exception.Message)"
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
        [System.Windows.MessageBox]::Show("启动本地预览失败：$($_.Exception.Message)", "错误", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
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
    if ($script:TaskState.Runner -and $script:TaskState.Runner.IsRunning) {
        [System.Windows.MessageBox]::Show("当前有任务正在执行中，请稍候完成。", "提示", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
        return
    }

    Write-Log $StartBanner
    Set-ActionButtonsEnabled -Enabled $false -ActiveText $BusyLabel

    $argParts = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $ScriptArgs
    $argLine = ($argParts | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '

    $runner = New-Object BlogAsyncRunner
    $runner.Start('powershell.exe', $argLine, $script:RepoRoot)

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(150)

    $script:TaskState.Runner = $runner
    $script:TaskState.Timer = $timer
    $script:TaskState.SuccessPopup = $SuccessPopup
    $script:TaskState.FailPrefix = $FailPrefix

    $timer.Add_Tick({
        param($sender, $e)
        try {
            $r = $script:TaskState.Runner
            if ($null -eq $r) {
                $sender.Stop()
                Set-ActionButtonsEnabled -Enabled $true
                return
            }

            foreach ($line in $r.DrainLines()) {
                if (-not [string]::IsNullOrWhiteSpace($line)) {
                    Write-Log $line
                }
            }

            if (-not $r.IsRunning) {
                $sender.Stop()
                foreach ($line in $r.DrainLines()) {
                    if (-not [string]::IsNullOrWhiteSpace($line)) {
                        Write-Log $line
                    }
                }
                $code = $r.ExitCode
                $okPopup = $script:TaskState.SuccessPopup
                $errPrefix = $script:TaskState.FailPrefix
                $script:TaskState.Runner = $null
                Set-ActionButtonsEnabled -Enabled $true
                Refresh-All
                Write-Log "任务结束，退出码：$code"
                if ($code -eq 0) {
                    if ($okPopup) {
                        [System.Windows.MessageBox]::Show($okPopup, "执行成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
                    }
                } else {
                    [System.Windows.MessageBox]::Show("${errPrefix}（退出码：$code），请查看下方操作日志。", "执行失败", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
                }
            }
        } catch {
            try { $sender.Stop() } catch {}
            $script:TaskState.Runner = $null
            Set-ActionButtonsEnabled -Enabled $true
            Write-Log "监听执行异常：$($_.Exception.Message)"
        }
    })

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

# Tab 5: 页面编辑交互逻辑
$ctrl['LstPages'].Add_SelectionChanged({
    $panels = @($ctrl['PnlPageHome'], $ctrl['PnlPageArchives'], $ctrl['PnlPageSearch'], $ctrl['PnlPageLinks'], $ctrl['PnlPageAbout'])
    $idx = $ctrl['LstPages'].SelectedIndex
    for ($i = 0; $i -lt $panels.Count; $i++) {
        if ($panels[$i]) {
            $panels[$i].Visibility = if ($i -eq $idx) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    }
})

function Escape-YamlStr {
    param([string]$Val)
    return $Val.Replace('\', '\\').Replace('"', '\"')
}

$ctrl['BtnChangeAvatar'].Add_Click({
    try {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = "图片文件|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
        $dlg.Title = "选择新的站点头像（自动缩至 <=512px PNG 并清除 EXIF）"
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }

        $dstDir = Join-Path $script:RepoRoot 'assets\img'
        New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
        $dstPath = Join-Path $dstDir 'avatar.png'

        $img = [System.Drawing.Image]::FromFile($dlg.FileName)
        $maxDim = 512
        if ($img.Width -gt $maxDim -or $img.Height -gt $maxDim) {
            $ratio = [Math]::Min($maxDim / $img.Width, $maxDim / $img.Height)
            $nw = [int][Math]::Round($img.Width * $ratio)
            $nh = [int][Math]::Round($img.Height * $ratio)
        } else {
            $nw = $img.Width; $nh = $img.Height
        }
        $bmp = New-Object System.Drawing.Bitmap($nw, $nh, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.DrawImage($img, 0, 0, $nw, $nh)
        $g.Dispose()
        $img.Dispose()
        $bmp.Save($dstPath, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()

        Write-Log "站点头像已更新并压缩至 ${nw}x${nh}（assets\img\avatar.png）。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("头像已更新并去除定位隐私！", "完成", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "更换头像失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnSaveHome'].Add_Click({
    try {
        $siteTitle = $ctrl['TxtSiteTitle'].Text.Trim().Replace("'", "''")
        $emoji = $ctrl['TxtSiteEmoji'].Text.Trim().Replace("'", "''")
        $subtitle = $ctrl['TxtSiteSubtitle'].Text.Trim().Replace("'", "''")
        $footer = $ctrl['TxtFooterText'].Text.Trim().Replace("'", "''")
        $pager = $ctrl['TxtPagerSize'].Text.Trim()
        if ($pager -notmatch '^\d+$' -or [int]$pager -lt 1) {
            [System.Windows.MessageBox]::Show("每页文章数请填写正整数。") | Out-Null
            return
        }

        $hugoPath = Join-Path $script:RepoRoot 'hugo.toml'
        $toml = [System.IO.File]::ReadAllText($hugoPath, [System.Text.Encoding]::UTF8)
        $toml = [regex]::Replace($toml, "(?m)^title\s*=\s*['""].*?['""]", "title = '$siteTitle'", 1)
        $toml = [regex]::Replace($toml, "(?m)^emoji\s*=\s*['""].*?['""]", "emoji = '$emoji'", 1)
        $toml = [regex]::Replace($toml, "(?m)^subtitle\s*=\s*['""].*?['""]", "subtitle = '$subtitle'", 1)
        $toml = [regex]::Replace($toml, "(?m)^customText\s*=\s*['""].*?['""]", "customText = '$footer'", 1)
        $toml = [regex]::Replace($toml, "(?m)^pagerSize\s*=\s*\d+", "pagerSize = $pager", 1)
        [System.IO.File]::WriteAllText($hugoPath, $toml, (New-Object System.Text.UTF8Encoding($false)))

        $menuName = $ctrl['TxtHomeMenuName'].Text.Trim()
        if (-not $menuName) { $menuName = '主页' }
        $homeBody = $ctrl['TxtHomeBody'].Text.TrimEnd()
        $homeOut = @"
---
menu:
    main:
        name: $menuName
        weight: -100
        params:
            icon: home
---

$homeBody
"@
        [System.IO.File]::WriteAllText((Join-Path $script:RepoRoot 'content\_index.md'), $homeOut, (New-Object System.Text.UTF8Encoding($false)))

        Write-Log "已保存主页欢迎语与站点基础设置。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("主页与站点设置已保存！", "保存成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "保存主页失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnSaveArchives'].Add_Click({
    try {
        $t = Escape-YamlStr ($ctrl['TxtArchTitle'].Text.Trim())
        if (-not $t) { $t = '归档' }
        $w = $ctrl['TxtArchWeight'].Text.Trim()
        if ($w -notmatch '^-?\d+$') { $w = '-70' }
        $menuBlock = if ($ctrl['ChkArchInMenu'].IsChecked) {
            "menu:`r`n    main:`r`n        weight: $w`r`n        params:`r`n            icon: archives"
        } else { "" }
        $out = "---`r`ntitle: `"$t`"`r`ndate: $($script:ArchivesDateCache)`r`nlayout: `"archives`"`r`nslug: `"archives`"`r`n"
        if ($menuBlock) { $out += "$menuBlock`r`n" }
        $out += "---`r`n"
        [System.IO.File]::WriteAllText((Join-Path $script:RepoRoot 'content\page\archives\index.md'), $out, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已保存归档页设置。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("归档页设置已保存！", "保存成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "保存归档页失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnSaveSearch'].Add_Click({
    try {
        $t = Escape-YamlStr ($ctrl['TxtSearchTitle'].Text.Trim())
        if (-not $t) { $t = '搜索' }
        $w = $ctrl['TxtSearchWeight'].Text.Trim()
        if ($w -notmatch '^-?\d+$') { $w = '-60' }
        $menuBlock = if ($ctrl['ChkSearchInMenu'].IsChecked) {
            "menu:`r`n    main:`r`n        weight: $w`r`n        params:`r`n            icon: search"
        } else { "" }
        $out = "---`r`ntitle: `"$t`"`r`nslug: `"search`"`r`nlayout: `"search`"`r`noutputs:`r`n    - html`r`n    - json`r`n"
        if ($menuBlock) { $out += "$menuBlock`r`n" }
        $out += "---`r`n"
        [System.IO.File]::WriteAllText((Join-Path $script:RepoRoot 'content\page\search\index.md'), $out, (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已保存搜索页设置。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("搜索页设置已保存！", "保存成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "保存搜索页失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnPickLinkImg'].Add_Click({
    try {
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = "图片文件|*.png;*.jpg;*.jpeg;*.webp;*.bmp"
        $dlg.Title = "选择友链本地图标（自动压缩至 <=256px）"
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $linksDir = Join-Path $script:RepoRoot 'content\page\links'
        New-Item -ItemType Directory -Force -Path $linksDir | Out-Null
        $leaf = Convert-CleanImage -SrcFile $dlg.FileName -DestDir $linksDir
        $ctrl['TxtLinkImg'].Text = $leaf
        Write-Log "友链图标已压缩并复制到 content\page\links\$leaf。"
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnLinkAdd'].Add_Click({
    $n = $ctrl['TxtLinkName'].Text.Trim()
    $u = $ctrl['TxtLinkUrl'].Text.Trim()
    $d = $ctrl['TxtLinkDesc'].Text.Trim()
    $i = $ctrl['TxtLinkImg'].Text.Trim()
    if (-not $n -or -not $u) {
        [System.Windows.MessageBox]::Show("请至少填写友链的「名称」和「网址」。") | Out-Null
        return
    }
    if ($u -notmatch '^https?://') {
        $u = "https://$u"
    }
    $script:LinksCollection.Add([PSCustomObject]@{ Title = $n; Description = $d; Website = $u; Image = $i })
    $ctrl['TxtLinkName'].Clear()
    $ctrl['TxtLinkUrl'].Clear()
    $ctrl['TxtLinkDesc'].Clear()
    $ctrl['TxtLinkImg'].Clear()
    Write-Log "已在列表新增友链「$n」（记得点击下方「保存友链页」生效）。"
})

$ctrl['BtnLinkDel'].Add_Click({
    $idx = $ctrl['GridLinks'].SelectedIndex
    if ($idx -lt 0) { [System.Windows.MessageBox]::Show("请先选中要删除的友链。") | Out-Null; return }
    $removed = $script:LinksCollection[$idx].Title
    $script:LinksCollection.RemoveAt($idx)
    Write-Log "已从列表移除友链「$removed」（点击「保存友链页」生效）。"
})

$ctrl['BtnLinkUp'].Add_Click({
    $idx = $ctrl['GridLinks'].SelectedIndex
    if ($idx -le 0) { return }
    $item = $script:LinksCollection[$idx]
    $script:LinksCollection.RemoveAt($idx)
    $script:LinksCollection.Insert($idx - 1, $item)
    $ctrl['GridLinks'].SelectedIndex = $idx - 1
})

$ctrl['BtnLinkDown'].Add_Click({
    $idx = $ctrl['GridLinks'].SelectedIndex
    if ($idx -lt 0 -or $idx -ge ($script:LinksCollection.Count - 1)) { return }
    $item = $script:LinksCollection[$idx]
    $script:LinksCollection.RemoveAt($idx)
    $script:LinksCollection.Insert($idx + 1, $item)
    $ctrl['GridLinks'].SelectedIndex = $idx + 1
})

$ctrl['BtnSaveLinks'].Add_Click({
    try {
        $t = Escape-YamlStr ($ctrl['TxtLinksTitle'].Text.Trim())
        if (-not $t) { $t = '友链' }
        $w = $ctrl['TxtLinksWeight'].Text.Trim()
        if ($w -notmatch '^-?\d+$') { $w = '-50' }
        $commentsVal = if ($ctrl['ChkLinksComments'].IsChecked) { 'true' } else { 'false' }

        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine("---")
        [void]$sb.AppendLine("title: `"$t`"")
        [void]$sb.AppendLine("slug: `"links`"")
        if ($script:LinksCollection.Count -gt 0) {
            [void]$sb.AppendLine("links:")
            foreach ($lk in $script:LinksCollection) {
                [void]$sb.AppendLine("  - title: `"$(Escape-YamlStr $lk.Title)`"")
                [void]$sb.AppendLine("    description: `"$(Escape-YamlStr $lk.Description)`"")
                [void]$sb.AppendLine("    website: `"$(Escape-YamlStr $lk.Website)`"")
                if (-not [string]::IsNullOrWhiteSpace($lk.Image)) {
                    [void]$sb.AppendLine("    image: `"$(Escape-YamlStr $lk.Image)`"")
                }
            }
        }
        if ($ctrl['ChkLinksInMenu'].IsChecked) {
            [void]$sb.AppendLine("menu:")
            [void]$sb.AppendLine("    main:")
            [void]$sb.AppendLine("        weight: $w")
            [void]$sb.AppendLine("        params:")
            [void]$sb.AppendLine("            icon: link")
        }
        [void]$sb.AppendLine("comments: $commentsVal")
        [void]$sb.AppendLine("---")

        [System.IO.File]::WriteAllText((Join-Path $script:RepoRoot 'content\page\links\index.md'), $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已保存友链页（共 $($script:LinksCollection.Count) 条友链）。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("友链页已保存！", "保存成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "保存友链页失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnSaveAbout'].Add_Click({
    try {
        $t = Escape-YamlStr ($ctrl['TxtAboutTitle'].Text.Trim())
        if (-not $t) { $t = '关于' }
        $d = Escape-YamlStr ($ctrl['TxtAboutDesc'].Text.Trim())
        $w = $ctrl['TxtAboutWeight'].Text.Trim()
        if ($w -notmatch '^-?\d+$') { $w = '-40' }
        $body = $ctrl['TxtAboutBody'].Text.TrimEnd()

        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine("---")
        [void]$sb.AppendLine("title: `"$t`"")
        [void]$sb.AppendLine("description: `"$d`"")
        [void]$sb.AppendLine("slug: `"about`"")
        [void]$sb.AppendLine("date: $($script:AboutDateCache)")
        if ($ctrl['ChkAboutInMenu'].IsChecked) {
            [void]$sb.AppendLine("menu:")
            [void]$sb.AppendLine("    main:")
            [void]$sb.AppendLine("        weight: $w")
            [void]$sb.AppendLine("        params:")
            [void]$sb.AppendLine("            icon: user")
        }
        [void]$sb.AppendLine("---")
        [void]$sb.AppendLine()
        [void]$sb.AppendLine($body)

        [System.IO.File]::WriteAllText((Join-Path $script:RepoRoot 'content\page\about\index.md'), $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
        Write-Log "已保存关于页。"
        Load-GitChanges
        [System.Windows.MessageBox]::Show("关于页已保存！", "保存成功", [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Information) | Out-Null
    } catch {
        Write-Log "保存关于页失败：$($_.Exception.Message)"
        [System.Windows.MessageBox]::Show($_.Exception.Message, "错误") | Out-Null
    }
})

$ctrl['BtnOpenHomeFile'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'content\_index.md') })
$ctrl['BtnOpenHugoToml'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'hugo.toml') })
$ctrl['BtnOpenArchFile'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'content\page\archives\index.md') })
$ctrl['BtnOpenSearchFile'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'content\page\search\index.md') })
$ctrl['BtnOpenLinksFile'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'content\page\links\index.md') })
$ctrl['BtnOpenAboutFile'].Add_Click({ Start-Process (Join-Path $script:RepoRoot 'content\page\about\index.md') })
$ctrl['BtnClearLog'].Add_Click({ $ctrl['TxtLog'].Clear() })

$window.Add_Closing({
    if ($script:TaskState.Timer) {
        try { $script:TaskState.Timer.Stop() } catch {}
    }
    if ($script:PreviewProcess -and -not $script:PreviewProcess.HasExited) {
        try { $script:PreviewProcess.Kill() } catch {}
    }
})

Refresh-All
$gitExe = Resolve-GitExe
Write-Log ("博客助手已就绪。" + $(if ($gitExe) { "检测到 Git：$gitExe" } else { "提示：未检测到 Git。" }))
$window.ShowDialog() | Out-Null
