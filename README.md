# 绿色金融与城市经济低碳转型

本仓库保存论文实证分析中可公开的复现代码与方法说明。原始数据、合并面板、回归输出、论文原稿及受版权保护的文献不进入 Git 历史。

## 当前复现范围

- 城市经济低碳转型的 2012—2023 年 EBM-GML 测度；
- NLSUM 与三类能源代理（3E_FULL）口径下 GF、GFP 及交互项的城市和年份双固定效应回归；
- 东中西东北、沿海、中心城市、绿色金融试验区承载城市代理和环境保护重点城市等预设分组分析；
- LP 可行性、动态恒等式、样本合并、聚类推断和多重检验核验。

## 仓库结构

```text
code/
  python/
    ebm_gml_engine.py
    build_full_period_ebm_gml.py
  stata/
    regress_nlsum_ebm_gml.do
    regress_3e_full_ebm_gml.do
    verify_3e_full_repeat.do
    regional_lct_heterogeneity.do
docs/
  METHOD_BOUNDARIES.md
```

## 运行环境

- Python 3.10 或更高版本；`numpy`、`pandas`、`scipy`。
- Stata 18；回归表需要 `estout`，小簇 wild bootstrap 需要 `boottest`。

仓库不提供研究数据。各输入表必须以 `Provname Cityname Year` 构成唯一键，测度投入产出必须为正值。GF、GFP 和控制变量由使用者合法取得并自行准备。

## EBM-GML 测度

`ebm_gml_engine.py` 是保留原校验哈希的冻结求解引擎；2012—2023 年复现应运行编排脚本 `build_full_period_ebm_gml.py`，不要把求解引擎保留的历史独立入口当作全期入口。

建议显式传入每个路径，避免依赖本地目录布局：

```bash
python code/python/build_full_period_ebm_gml.py \
  --engine code/python/ebm_gml_engine.py \
  --nlsum-panel /path/to/nlsum_panel.csv \
  --nlsum-allocation /path/to/nlsum_allocation.csv \
  --three-energy-file /path/to/three_energy_audit.csv \
  --output-dir /path/to/results/ebm_gml_2012_2023
```

脚本运行时核验城市—年份唯一键、平衡面板、正投入产出、省级能源核平、插值标记、LP 可行性和动态恒等式。公开式 super EBM 若出现不可行观测，会写入诊断文件；完整动态链以 regular EBM 共同全局前沿为准。

## Stata 回归

NLSUM 主回归 do 文件依次接收“实证项目根目录、测度短名 CSV、输出目录”。3E_FULL do 文件还把可复核的运行标签作为第一个参数。例如：

```stata
do "code/stata/regress_nlsum_ebm_gml.do" ///
   "/path/to/empirical-project" ///
   "/path/to/LCT_EBM_GML_2012_2023_Stata短名.csv" ///
   "/path/to/results/nlsum"

do "code/stata/regress_3e_full_ebm_gml.do" ///
   "A" "/path/to/empirical-project" ///
   "/path/to/LCT_EBM_GML_2012_2023_Stata短名.csv" ///
   "/path/to/results/three_energy/runA"

do "code/stata/regress_3e_full_ebm_gml.do" ///
   "B" "/path/to/empirical-project" ///
   "/path/to/LCT_EBM_GML_2012_2023_Stata短名.csv" ///
   "/path/to/results/three_energy/runB"

do "code/stata/verify_3e_full_repeat.do" ///
   "/path/to/results/three_energy"
```

区域脚本接收“实证项目根目录、低碳测度数据根目录”。它还需要各既有 LCT 家族的已生成分析面板；具体相对路径和变量名见脚本开头。

```stata
do "code/stata/regional_lct_heterogeneity.do" ///
   "/path/to/empirical-project" "/path/to/lct-data-root"
```

## 重要方法边界

- 动态 LCT 与静态 LCEE 分开解释，不依据回归显著性筛选指标或样本。
- 城市能源均为代理口径：夜间灯光分配数据不是城市能源统计；三类能源数据包含插值且不覆盖全部终端能源。
- 公开公式的超效率 EBM 可能出现结构性不可行。代码完整记录失败观测，不静默删除、插值或改换模型。
- 正交互项本身不足以证明正向调节；需同时检查实际 GFP 支持范围内的条件边际效应。
- 分组结果同时检查正式组间斜率差、小簇 wild bootstrap 和更宽检验族的 FDR 敏感性。

详见 [方法边界与复现纪律](docs/METHOD_BOUNDARIES.md)。

## 发布边界

`.gitignore` 默认排除常见数据、Office、结果、日志、图形、压缩包和本地凭据文件。若未来公开数据，应先确认来源许可、脱敏状态及变量字典，并采用独立的公开数据目录或 Release。
