import pandas as pd
import os

# ================= 配置区域 =================
# 你的文件路径
file_path = '/Users/feiyang/Desktop/实证研究/所有变量.xlsx'
# 输出文件路径 (整合好的数据)
output_data_path = '/Users/feiyang/Desktop/实证研究/整合完成数据_Cleaned.xlsx'
# 输出文件路径 (剔除原因报告)
output_report_path = '/Users/feiyang/Desktop/实证研究/数据剔除报告.txt'

# 匹配的主键列 (确保所有Sheet里这些列名一致)
merge_keys = ['Year', 'Provname', 'Cityname']
# ===========================================

def build_city_province_map(all_sheets):
    """用其他表中的城市-省份对应关系，修复个别表 Provname 缺失的问题。"""
    pairs = []

    for _, df in all_sheets.items():
        df.columns = df.columns.str.strip()
        if all(key in df.columns for key in merge_keys):
            tmp = df[['Provname', 'Cityname']].dropna().drop_duplicates()
            pairs.append(tmp)

    if not pairs:
        return {}, pd.DataFrame(columns=['Provname', 'Cityname'])

    city_prov = pd.concat(pairs, ignore_index=True).drop_duplicates()
    prov_counts = city_prov.groupby('Cityname')['Provname'].nunique()
    ambiguous_cities = prov_counts[prov_counts > 1].index

    city_to_prov = (
        city_prov[~city_prov['Cityname'].isin(ambiguous_cities)]
        .drop_duplicates('Cityname')
        .set_index('Cityname')['Provname']
        .to_dict()
    )
    ambiguous_pairs = city_prov[city_prov['Cityname'].isin(ambiguous_cities)]

    return city_to_prov, ambiguous_pairs

def integrate_data(file_path):
    print(f"正在读取文件: {file_path} ...")
    
    try:
        # 读取Excel中的所有Sheet，返回一个字典
        all_sheets = pd.read_excel(file_path, sheet_name=None)
    except FileNotFoundError:
        print("错误：找不到文件，请检查路径是否正确。")
        return

    data_frames = []
    city_to_prov, ambiguous_pairs = build_city_province_map(all_sheets)
    fix_report_lines = []
    
    # 1. 预处理：重命名变量以防冲突
    print("正在处理各个Sheet并重命名变量...")
    for sheet_name, df in all_sheets.items():
        # 去除列名的首尾空格
        df.columns = df.columns.str.strip()
        
        # 检查主键是否存在
        if not all(key in df.columns for key in merge_keys):
            print(f"警告：Sheet '{sheet_name}' 缺少主键列 {merge_keys}，已跳过。")
            continue

        missing_prov_before = df['Provname'].isna().sum()
        if missing_prov_before > 0:
            fill_values = df.loc[df['Provname'].isna(), 'Cityname'].map(city_to_prov)
            can_fill = fill_values.notna()
            df.loc[df['Provname'].isna(), 'Provname'] = fill_values
            fixed_rows = int(can_fill.sum())
            msg = f"Sheet '{sheet_name}' 修复 Provname 缺失 {fixed_rows}/{missing_prov_before} 行"
            print(msg)
            fix_report_lines.append(msg)
            
        # 找出非主键的变量列
        value_cols = [c for c in df.columns if c not in merge_keys]
        
        # 重命名变量：格式为 "原变量名_Sheet名"
        # 这样做是为了解决你截图中出现的变量名重复问题（如EEP出现了两次）
        # rename_map = {c: f"{c}_{sheet_name}" for c in value_cols}
        rename_map = {c: f"{c}" for c in value_cols}
        df_renamed = df.rename(columns=rename_map)
        
        data_frames.append(df_renamed)

    if not data_frames:
        print("没有有效的数据表被处理。")
        return

    # 2. 合并数据 (先用 Outer Join 保留所有记录以便分析缺失)
    print("正在合并数据...")
    from functools import reduce
    # 使用 reduce 函数依次合并所有 dataframe
    df_merged = reduce(lambda left, right: pd.merge(left, right, on=merge_keys, how='outer'), data_frames)
    
    # 3. 分析缺失数据并生成报告
    print("正在分析缺失数据...")
    
    # 找出包含至少一个 NaN 的行
    rows_with_nan = df_merged[df_merged.isna().any(axis=1)]
    
    report_lines = []
    report_lines.append(f"=== 数据处理报告 ===")
    report_lines.append(f"原始合并后总行数: {len(df_merged)}")
    report_lines.append(f"存在缺失值的行数 (将被剔除): {len(rows_with_nan)}")
    report_lines.append(f"最终保留行数: {len(df_merged) - len(rows_with_nan)}\n")
    report_lines.append("=== 主键修复情况 ===")
    if fix_report_lines:
        report_lines.extend(fix_report_lines)
    else:
        report_lines.append("未发现需要修复的 Provname 缺失。")
    report_lines.append("")
    report_lines.append("=== 多省同名城市检查 ===")
    if ambiguous_pairs.empty:
        report_lines.append("未发现无法唯一匹配省份的城市名。")
    else:
        report_lines.append(ambiguous_pairs.to_string(index=False))
    report_lines.append("")
    report_lines.append("=== 剔除城市详情 (仅列出受影响的城市) ===")
    
    # 按城市分组统计缺失情况
    dropped_cities = rows_with_nan.groupby(['Provname', 'Cityname'])
    
    for (prov, city), group in dropped_cities:
        missing_years = group['Year'].tolist()
        # 找出这个城市具体缺失了哪些列
        # 检查该城市所有缺失行中，哪些列是全空的或者部分空的
        missing_cols = group.columns[group.isna().any()].tolist()
        
        # 格式化输出
        years_str = ", ".join(map(str, sorted(missing_years)))
        cols_str = ", ".join(missing_cols)
        
        report_lines.append(f"城市: {prov}-{city}")
        report_lines.append(f"  - 剔除年份: {years_str}")
        report_lines.append(f"  - 缺失变量来源: {cols_str}")
        report_lines.append("-" * 30)

    # 4. 剔除缺失值 (Inner Join 效果)
    df_final = df_merged.dropna()
    
    # 排序：按省份、城市、年份
    df_final = df_final.sort_values(by=['Provname', 'Cityname', 'Year'])

    # 5. 保存结果
    print(f"正在保存最终数据到: {output_data_path}")
    df_final.to_excel(output_data_path, index=False)
    
    print(f"正在保存剔除报告到: {output_report_path}")
    with open(output_report_path, 'w', encoding='utf-8') as f:
        f.write("\n".join(report_lines))

    print("处理完成！")

if __name__ == '__main__':
    integrate_data(file_path)
