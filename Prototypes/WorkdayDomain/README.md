# 本地工作日历与下班倒计时 · 基础领域层
纯 Swift Foundation，已供 0.5.0 候选的 App/WidgetKit 两端和本地测试复用。没有默认工资／班表；源码测试仅含合成数据。该版本尚未在真机验收。

1. 用每年起始月日及一组 `Shift(开始分钟, 结束分钟)` 建立 `ShiftSeason`；最早标记之前沿用上一年最后一个季节。按使用者配置的 ISO 工作星期建立 `WorkPolicy`。
2. 创建 `WorkCalendarEngine(policy:overrides:)`。整日人工覆盖胜于已公布调休，再按默认星期；2026/2027 范围之外返回未知，不拿周末代替官方全年工作日。
3. 将任意绝对时刻传给 `evaluate(at:pay:)`；工作地区固定上海，不随手机旅行切换。未传月薪就只算班次。状态含班前、工作、午休、已下班、休息日、未知。
4. `elapsedSeconds` / `scheduledSeconds` 只计有效工作；`secondsUntilOffDuty` 使用真实下班时刻，**包含**尚未度过的午休；`nextChange` 用作桌面建议时间，`nextWorkingStart` 是严格晚于当前的下一段开始。没有后台计时器。
5. 月薪除当月有效工作日后，再按当日有效时长摊。休息日今日不累计、先前月份内累积仍保留。空金额、未知年或全月全休与 0 元不同。仅在显示最终金额时用 `Earnings.roundedCNY`；估算不代表实际入账或工资结算规则。

运行 `./Scripts/check-workday.sh`（macOS Xcode，或 Linux Swift 6 / Foundation）。[公告来源、算法及设计边界](../../docs/SCHEDULE-MODULE-DESIGN.md)。 0.5 候选已连接工作台、实例本地授权字段、导出过滤和桌面快照；尚待真机核对午休、节后及跨月切换。
