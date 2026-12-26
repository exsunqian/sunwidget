# 日历与手填图表 · 离线示例

这些可直接通过 SunWidget 的“新建或导入组件 → 导入包”打开；需要支持相应模块的开发版。它们使用可视工作台同样的模块，不重复计入模块或模板数量。

| 文件 | 展示内容 | 数据来源 |
| --- | --- | --- |
| [PocketMonth.wpack](PocketMonth.wpack) | 当月日历与今天 | 本机日期，不访问日程 |
| [WeekMemo.wpack](WeekMemo.wpack) | 本周日期及一句重点 | 本机日期及手填文案 |
| [MonthTrail.wpack](MonthTrail.wpack) | 当月日期点阵 | 本机日期；不是打卡记录 |
| [ReadingLog.wpack](ReadingLog.wpack) | 阅读时长折线 | 手填示例，单位分钟 |
| [CashFlow.wpack](CashFlow.wpack) | 正负收支差额柱 | 手填示例，单位元；不连接银行 |

图表在“可视组装 → 点图表模块 → 手填数列”修改。示例顺序就是图上从左到右的顺序。保存后仍可在 JSON 中看到同样的 `samples` 数组，并可导出到本地。
