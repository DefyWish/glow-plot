# GlowPlot · 辉光绘图工作站

macOS 14 及以上的全键盘科研绘图应用。当前版本为 0.5.0，安装包面向 Apple Silicon。独立运行，内含 Glow Mono SC 中文像素字体，不需要安装 Ghostty、Python、Conda 或其他运行环境。菜单在屏幕底部，按 ⌘1 看键位。底部的 ^ 表示 Control。用 Ctrl+F 打开绘图菜单，Ctrl+G 切换主屏颜色，F 和 G 均指字母键。

[下载 Apple Silicon 版](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-0.5.0-arm64.zip) · [观看 32 秒实操视频](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-0.5.0-Demo.mp4) · [下载模拟数据](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-Orbit-0.5.0.zip) · [English](README.md)

![三组轨迹同步回放](docs/comparison.jpg)

解压后将 GlowPlot.app 移入“应用程序”。本版采用本机临时签名，未经 Apple 公证。如果系统拦截，可参考 [Apple 的说明](https://support.apple.com/102445)，或按文末说明自行编译。

## 分子结构与轨迹

在 GlowPlot 的命令行输入 `reel green` 或按 ⌘P，播放自带的三组模拟轨迹。Orbit 由六条理想化的螺旋链组成，坐标来自几何函数。示例用于展示软件，配乐为 Relay-03。屏幕中的转动包含相机运动，输入 `spin off` 可关闭自动旋转。

用 ⌘O 同时选择一个 PDB 和一至三个 XTC 或 DCD，也可以把文件一起拖进主屏。单独打开 PDB 可查看静态结构或多模型文件。单独打开 XTC、DCD 时显示点云，配上原子数和原子顺序相符的 PDB 后可绘制蛋白质 Cα 和常见核酸的 P 骨架。程序只校验原子数。比较多条轨迹时，各组帧数须一致，按帧序号同步。不同采样间隔需要事先处理。

从初始目录逐行输入以下命令即可复现演示的主要操作。最后一张图显示第一组的接触数随帧序号的变化。

```text
cd Orbit
open Coil.pdb
md Coil.pdb A.xtc B.dcd C.xtc
frame 201
metrics Run.csv
open Run.csv
plot line A C
export console Plot.png
```

空格暂停或继续，左右键逐帧移动，上下键每次移动十帧，Home 和 End 跳至首尾。按 1、2、3 单独查看一组，按 0 回到并排模式。拖动主屏旋转结构。Ctrl+G 切换单色荧光，⌘8 切换玻璃状态，⌘9 导出当前画面，⌘S 保存测量表，Esc 退出回放或取消读取。文件名含空格时加双引号。

Contacts 统计距离不超过 0.8 nm 的骨架位点对，同一条链中序号相差不超过三个位点的配对不计。每对只计一次。Rg 为各显示位点到几何中心距离的均方根，单位为 nm，各位点等权。程序直接用输入坐标测距，周期边界下请先让分子完整并处理跨盒问题。点云模式仅提供 Rg。XTC 时间以 ps 写入表格，DCD 使用帧序号。

每条二进制轨迹均匀抽取至多 3,000 帧、400 万个显示位点坐标，保留首尾帧。表格沿用从 1 开始的原始帧号。超出抽样密度时，`frame` 定位到最近的保留帧。单帧最多显示 20 万个位点。支持标准 XTC 和两种字节序的 32 位坐标 DCD，DCD 的坐标单位按 Å 读取。`.glow` 工程保存工作表和图表设置，轨迹保留在原文件中。

在 macOS 终端也可以直接启动已安装的工作站。

```sh
open -na /Applications/GlowPlot.app --args --reel green
open -na /Applications/GlowPlot.app --args --md "$HOME/GlowPlot/Orbit/Coil.pdb" "$HOME/GlowPlot/Orbit/A.xtc"
```

## 第一次启动

第一次打开时，工作站在用户主目录下创建 `~/GlowPlot`，把缺少的演示文件复制到这里。示例数据为模拟数值。左侧是 4∶3 的显像屏，右侧是圆形数据监视屏、三只旋钮和三个拨杆。底部辉光管时钟显示本机时间。窗口放大时两部分等比缩放。工作站使用自己的命令解释器，命令在本机处理。

启动时选中 `BCA_standard.csv`。按回车打开，再按一次回车弹出图表菜单，按 1 画散点图。按 ⌘5 做线性拟合。按右箭头逐点查看样本名和坐标。按 ⌘9 之后按 3 导出整台控制台，文件默认保存在当前工作目录。已有同名文件时再次回车确认，Esc 取消。

同样的操作可以逐行键入。

```text
cd 实验记录/1987-12-16
ls
open BCA_standard.csv
plot scatter A B
fit linear
inverse 0.350
title BCA 标准曲线
export console BCA.png
save BCA.glow
```

在这个例子中，读取到 7 对数据，回归直线为 y = 0.001x + 0.05，R² 约为 0.99977，读数 0.350 对应的 X 为 300。输入 `demo` 回到初始目录。使用 `pwd` 确认当前目录，`ls` 刷新列表。

## 圆形辅助屏

鼠标可以直接操作右侧面板。点刻度选档，点旋钮左右两侧减档或加档，点中心循环换挡。按住中心上下或左右拖，或沿上缘的弧线转动。鼠标滚轮和触控板双指滚动也能调档。亮度转到 0 即关屏。点拨杆、指示灯或下排铭牌可切换开关，也可按住拨杆向上或向下拨动。锁定时先点中间的锁定拨杆解锁，再调整倍率和模式。原有键位保持不变。

图表默认不加文件名和图种标题，保留坐标、单位、误差棒类型等读图信息。可用 `title 标准曲线` 手动加图题，单独执行 `title` 清除。

输入 `open Signal.tsv`，按 → 移到 B 列。按 ↑ ↓ 浏览单元格，圆屏中的竖线跟随当前读数。输入 `plot line A B` 后用 ← → 移动主屏光标，再按 ⌘= 放大选中波段。按 ⌘K 锁住辅助屏，黄灯亮起。此时切换图表或打开另一份 CSV，辅助屏仍保留刚才的波形。再次按 ⌘K 恢复联动。

| 按键 | 命令 | 用途 |
|---|---|---|
| ⌘D | `scope off`、`scope on` | 单独关开辅助屏。关屏后呈灰白色，再次通电恢复上次亮度 |
| ⌘[、⌘] | `scope prev`、`scope next` | 中央旋钮切换六档模式 |
| ⌘−、⌘= | `scope zoom 1`、`2`、`4`、`8` | 左侧旋钮调整倍率。波形沿横轴放大，散点围绕选中点双轴放大 |
| ⌘;、⌘' | `scope light 0` 至 `scope light 4` | 右侧旋钮调整亮度，0 档关机 |
| ⌘G | `grid` | 切换当前主图网格，绿灯指示网格状态 |
| ⌘K | `scope hold`、`scope live` | 切换锁定或恢复联动。锁定后可调整亮度和电源，切换模式或倍率前先解锁 |
| ⌘L | `lang` | 切换控制面板的中英文刻字和铭牌 |

启动时圆屏显示水平待机线。浏览文件时，对不超过 512 KiB 的 CSV 或 TSV 预览最后一列数值的波形。`scope file` 查看文件名、目录、大小和可用的行列数。`scope trace` 显示原始列波形，`scope dist` 显示分布，`scope stat` 查看有效样本数、均值、样本 SD 和极值，`scope cursor` 定位单元格或数据点。图表模式下的统计和波形通常读取 Y 列，组图读取当前组。辅助屏中较密集的波形会抽取各段极值，主屏的统计仍使用原始表格。

`scope auto` 根据主屏切换。回归和四参数拟合进入残差图，PCA 显示前 16 个主成分以内的碎石图，热图用方向键逐行看轮廓。箱线图、小提琴图和均值图显示对应组的原始观测。生存曲线显示当前时刻的风险集人数、事件和删失数。锁定状态和辅助屏设置仅在本次运行有效。CONSOLE 导出保留锁定画面或关屏效果，RAW 和 CRT 不包含右侧面板。

## 全键盘工作流

| 按键 | 功能 |
|---|---|
| ↑ ↓、回车、退格 | 选择文件，打开或进入目录，返回上级目录 |
| Tab、Ctrl+P / Ctrl+N、Ctrl+U | 补全命令或路径，调取历史，清空输入 |
| ⌘O、⌘V | 选择文件、粘贴路径或命令。系统文件选择器可用 ⌘⇧G 输入路径 |
| Ctrl+F、Ctrl+G | 绘图菜单、主屏配色 |
| F1…F4 或 ⌘1…⌘4 | 帮助、工作表、绘图菜单、统计与拟合 |
| 方向键、Page Up / Down | 移动或翻页。图上 ← → 逐点读数，Esc 退出读数 |
| 空格 | 工作表第一次按下时开始重新选列，随后依次加入或移除各列 |
| Ctrl+E、回车、Esc | 编辑当前单元格、确认、取消。原始数据文件不会随单元格修改而自动改变 |
| F5…F9 或 ⌘5…⌘9 | 线性拟合、图形参数、配色、玻璃磨损、导出图片 |
| F10 或 ⌘0 | 回到文件浏览器。F2 返回当前工作表，输入 graph 返回已有图表 |
| ⌘Z / ⌘⇧Z | 撤销与重做，最多 24 步 |
| ⌘S、⌘C | 另存工程、复制当前命令或单元格或统计报告 |
| ⌘I、⌘B、⌘L、⌘⇧M | 隐藏右侧控制面板、单色切换、切换铭牌语言、静音 |
| ⌘⌃F、⌘W、⌘Q | 全屏、关闭窗口、退出 |

菜单里可直接按数字，也可用方向键和回车。输入命令前无需进入其他模式。输入法切换到英文能直接输入命令，中文用于文件名、列名和图题。

## 使用自己的数据

在目录里输入 `cd ~/Downloads`，然后输入 `ls`。选中文件按回车，或输入 `open "my data.csv"`。也可按 ⌘O 从任意位置打开，工作目录仍然是原目录。导出时可以带绝对路径，如 `export crt ~/Desktop/figure.png`。

支持 UTF-8、带 BOM 的 UTF-16，逗号、Tab 或分号分隔。引号可包裹英文逗号和换行，双引号写两次表示转义。默认通过首行推断表头，`open0 file.csv` 强制无表头，`open1 file.csv` 强制有表头。Excel 用户先另存为 UTF-8 CSV。输入文件限 32 MB、约 200 万单元格、1024 列以内。

首列是样本名或 ID 时单独标记为 ID，其余列从 A 开始。打开文件默认选中前两列数值。可按空格手工选列，也可输入 `select A C` 或 `select *`。列字母以屏幕显示为准。显式输入列名时，带空格的名字用双引号括起。

| 命令示例 | 对应的示例数据与含义 |
|---|---|
| `plot scatter A B` | BCA_standard.csv，A 为 X，B 为 Y |
| `plot line A B` | Signal.tsv，按文件顺序连接完整数值对 |
| `plot bar A` | Groups.csv，每行一根柱。指定两列则首列为类别，次列为数值 |
| `plot hist B` | Groups.csv，频数直方图。用 bins 12 或 bins auto 调整 |
| `plot box *` | Groups.csv，各列一组，线性插值四分位数，须线止于 1.5 IQR 内最远观测值 |
| `plot heatmap *` | Matrix.csv，原始矩阵按同一色阶映射，缺失为黑色，最多 240 行、64 列 |
| `plot pca *` | Matrix.csv，每行一个观测，每列一个变量。中心化但不标准化，最多 128 个变量 |
| `plot volcano A B` | Effects.csv，A 为 log2FC，B 为已计算的 p 值或 q 值，必须在 (0,1] 内。阈值为 0.05 和绝对值 1。左侧加号、右侧方框 |

直方图与单列柱状图可直接在当前列按 Ctrl+F 选择。多列箱线图、热图、PCA 在未手选时默认使用全部数值列。空值、非数字和非有限数不作为 0。散点、回归、配对检验按完整数值对，PCA 按完整行，分组检验按各组有效值计算。图表右上角的 -N 代表跳过的观测数或单元格数。折线图跨过缺失行连接前后有效点。

## 新增的 12 种统计图

按 ⌘3 打开绘图菜单。第一页保留原来的八个数字键。按 → 到第二页 GROUPS，按 ← 从第一页直达第三页 ANALYSIS。每页按 1–6 直接作图。作图后可用 ← → 读数，按 Esc 收起光标。⌘6 调整当前图参数。以下示例文件都在 `~/GlowPlot`，在其他目录时先输入 `demo`。

试画第一张小提琴图，打开 `Replicates.csv` 后依次按 ⌘3、→、1。也可以逐行输入下面的命令，先看分布，再将同一组数据改画为均值和 95% 置信区间。

```text
open Replicates.csv
plot violin *
plot mean *
error ci
glow amber
export crt replicates-ci.png
```

| 第二页 | 命令 | 示例文件 | 图上读数 |
|---|---|---|---|
| 1 小提琴图 | `plot violin *` | Replicates.csv | 方框表示中位数，粗线为 Q1 到 Q3，各组按各自峰值定宽 |
| 2 分组点图 | `plot strip *` | Replicates.csv | 每点为一条原始观测，横线为均值，横向错开仅用于避免重叠 |
| 3 均值误差棒 | `plot mean *` | Replicates.csv | 默认样本 SD。`error sem` 用标准误，`error ci` 用双侧 Student t 95% 均值置信区间，`error sd` 切回 |
| 4 配对连线图 | `plot paired A B C` | Groups.csv | 每行同一对象，按选列顺序连线。末值低于首值时用虚线。2–8 列，最多 500 个完整对象 |
| 5 核密度图 | `plot density *` | Replicates.csv | 每列独立估算高斯核密度，同屏最多 4 组 |
| 6 经验累积分布图 | `plot ecdf *` | Replicates.csv | 阶梯高度为小于或等于横坐标值的观测比例，相同数值一起跳升，最多 4 组 |

小提琴图和核密度图以 0.9 × min(SD, IQR / 1.34) × n^(-1/5) 为带宽。IQR 为 0 时用 SD 代替括号内的值。曲线画到观测范围两端各延伸 3 倍带宽，每组需要 2–20,000 个有变异的数值。小提琴图、分组点图和均值图最多 10 组。单组统计按列忽略无效值，配对图只连接所选列都有效的行。

| 第三页 | 命令 | 示例文件 | 图上读数 |
|---|---|---|---|
| 1 Pearson 相关矩阵 | `plot corr *` | Matrix.csv | 2–14 列统一取完整行，N 为实际样本数。单元格保留正负号，方向键可读更多位数 |
| 2 正态 Q–Q 图 | `plot qq A` | Replicates.csv | 按 (i−0.5)/n 计算理论分位数，参考线通过第一、第三四分位点 |
| 3 残差图 | `plot residual A B` | Readings.csv | 用 A 预测 B，横轴为带截距线性回归的拟合值，纵轴为观测值减拟合值 |
| 4 Bland–Altman 一致性图 | `plot bland A B` | Readings.csv | 横轴为两次读数的均值，纵轴为 A−B。实线为平均差，虚线为平均差 ± 1.96 倍差值样本 SD |
| 5 森林图 | `plot forest A B C` | Intervals.csv | 输入估计值、下限、上限，首列 ID 作标签。最多 14 行，线性坐标，`ref 0` 或 `ref 1` 设置参考线，区间直接取自表格 |
| 6 Kaplan–Meier 生存曲线 | `plot km A B C` | Survival.csv | 依次选时间、事件、分组。1 为事件，0 为右删失。加号表示删失，最多 4 组 |

生存曲线的时间须非负。使用菜单自动选列时会识别 Arm、Group、组别或分组。输入 `plot km A B` 即可画全体样本。读数栏中 risk 为该时刻前的风险集人数，d 为事件数，c 为删失数。同一时刻先计算事件，再移除删失样本。

## 统计与标准曲线

`stats *` 显示样本数、缺失数、均值、样本标准差、极值和四分位数。`corr A B` 为双侧 Pearson 相关。`welch A B` 为独立样本双侧 Welch t 检验。`paired A B` 为配对双侧 t 检验。`anova A B C` 为普通单因素方差分析，各组按列输入。用 `report result.txt` 导出最近一次统计或拟合参数报告。

在散点图上用 `fit linear` 做带截距的最小二乘回归。也可打开 Curve.csv 输入 `fit 4pl`。四参数模型采用 y = A + (D−A)/(1+(C/x)^B)，其中 A 为零点响应，D 为高端渐近响应，C 为半程 X，B 为正的 Hill 指数。拟合未加权，支持上升和下降，要求非负 X、至少五个不同的 X、最多 4096 个完整点。使用 `params` 查看参数，`predict 32` 由 X 预测 Y，`inverse 1` 由 Y 反算 X。超过观测 X 范围时会显示 OUTSIDE X RANGE。用 `fit off` 取消拟合。

`title 标准曲线`、`xlabel 浓度`、`ylabel OD562`、`xrange 0 600`、`yrange 0 0.8`、`grid off` 调整图形。范围参数可用 auto 自动确定。图形类型改变会重置坐标设置。

## 显示与输出

默认复古彩色。按 Ctrl+G 或 ⌘7，再按 1 彩色、2 红色、3 琥珀色、4 绿色。也可用 `glow color`、`glow red`、`glow amber`、`glow green` 切换主屏。F8 或 `glow normal`、`glow worn`、`glow damaged` 切换玻璃效果。单色模式保留深灰玻璃和仪表原色。工作站的 Damaged 保留细微划痕、扫描线和噪点，去掉紫斑。

| 输出 | PNG 尺寸 | 内容 |
|---|---|---|
| `export raw figure.png` | 2048 × 1536 | 纯图表 |
| `export crt figure.png` | 2048 × 1536 | 显像管与玻璃效果 |
| `export console figure.png` | 2816 × 1536 | 完整显像管和右侧控制面板当前画面 |

不填文件名时自动按源文件名和模式命名。导出图不含快捷键、命令行与临时读数光标。`save study.glow` 保存含数据快照、选列、图表参数、配色的工程。`open study.glow` 重新打开。`write edited.csv` 将表格另存为 CSV。统计报告单独保存。更换文件会清除撤销记录。

## 源码

在安装了 Xcode Command Line Tools 的 Mac 上进入源代码目录，执行 `./build.sh -O -whole-module-optimization`。生成的应用在 build.noindex/GlowPlot.app。运行 `build.noindex/GlowPlot.app/Contents/MacOS/GlowPlot --verify` 启动实机自测，需要可用的图形会话和 Metal。测试使用单独目录，不接触用户工作表。

入口和按键在 Station.swift、Keys.swift，命令在 Workbench.swift，数据处理在 Table.swift。绘图主逻辑在 Graph.swift 和 Canvas.swift，新增图表计算与绘制在 Distributions.swift 和 StatDrawing.swift，屏幕在 Views.swift，着色器在 Resources/CRT.metal。Analysis.swift 和 Curve.swift 实现统计与拟合。Scope.swift 生成数据监视画面。PanelControls.swift 处理面板鼠标操作，Panel.m 绘制控制面板、玻璃、旋钮和拨杆，Nixie.m 绘制辉光管时钟。许可证和中文字体来源见 LICENSE、NOTICE 与 Resources/fonts。

## 许可

本版采用 [MIT + NO CLAUDE 1.0](LICENSE) 源码可用许可证，第二节排除了 Anthropic 及条款中列出的其他主体。字体与 xdrfile 沿用各自的许可，详见 [NOTICE](NOTICE)。
