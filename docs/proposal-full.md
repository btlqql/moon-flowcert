# MoonFlowCert 完整项目申报书

项目版本为 0.2.1，参赛账号 btlqql，主要实现语言 MoonBit，
源码采用 MIT 许可证。
[GitHub 仓库](https://github.com/btlqql/moon-flowcert) · [MoonCakes 包](https://mooncakes.io/docs/btlqql/moon_flowcert@0.2.1)

## 使用对象与需求

运维与业务系统在分配容量、采购运输或设置渠道最低配额时，需要同时满足
供给、需求、容量上限和最低供货约束。业务方还需要解释某份计划为何可行，
为何已达到所设模型的最小成本，或者哪个集合的供需无法满足。
结果的复核可以发生在一个独立系统中，因此检查器只依赖模型和证书。

以承运商调价为例。企业已经排定发运计划，改价后如果重新分配，
既涉及多个渠道的最低配额，也可能要求仓库重排作业。采购团队需要知道
当前计划可以接受的单价范围。若超出范围，还需要一个满足全部配额、
总成本更低的备选方案，供另一位审核人按原始约束复算。

MoonFlowCert 将这些任务统一为有下界的整数最小费用循环。
正供给量表示净流出，负供给量表示净流入。每条边保留输入序号，
可对应业务记录。负费用可表示返利或回收收益，容量上限使其最优值有限。

## 已实现的公共接口与工具

公共库提供 Problem、Arc、Solution、Cut、Outcome，
以及 solve、verify_optimal、verify_infeasible。
输入模型使用零起始节点号和 Int64 供给、容量与费用。
支持自环、平行边、多供需点以及零流量但存在负费用循环的模型。

文件工具读取一份 JSON 请求。problem 为结构化模型，或包含
DIMACS p min 文本的字符串。响应给出 certificate 和 verified。
将原响应的 certificate 填入新请求后，可通过同一工具独立复核。
大整数以十进制字符串输出。正常完成但模型不可行时返回经过验证的割证书。
无效输入和运行预算耗尽分别返回相应错误并以状态 2 退出，证书验证失败返回状态 1。
[普通使用入口](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/README.md)

## 原始请求校验与独立复核

0.2.1 的库入口 `execute_text` 与文件工具共用同一解析流程。解析时保留数字原文，
并在对象字段被覆盖前拒绝重名键。例如，供给量 `1.0000000000000000001` 经浮点
舍入会变成 1。本版核对整数词法，拒绝这类请求。十六进制前缀、数字分隔符、
重复字段等异常请求也加入实际文件测试。对已解析的 `Json` 数据，调用方
可用 `execute` 复核模型和证书，但无法从中恢复已经丢失的数字原文或重复字段。

独立复核示例以 DIMACS 文本重述直达承运商的运输需求，另附固定方案与报价证明。
将负环消除预算设为 0 后，仍可核对总成本 19 与报价区间 [3, 8]。将上限改为 7，
验证失败。去除两份证明并保持相同预算，求解器返回资源不足。
[复核请求](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/examples/audit/dimacs-quote.json) · [输入回归测试](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/request_wbtest.mbt)

## 本期新增的单边运价审查

0.1.1 已提供定价后的最优流与不可行证书。0.2.0 新增 `PriceRange`、
`price_range` 和 `verify_price_range`，可针对已核验的当前方案求出
单条边的完整整数报价区间，并保存两端的节点势及越界后更便宜的备选流。
JSON 和 DIMACS 请求均按输入顺序指定从零开始的 `price_arc`，平行线路
可各自询价。将原模型、该边的序号和返回的 `certificate`、`price_range`
一并提交，即可在另一进程验证报价。所选方案与其他成本、约束固定，
允许区间端点出现同价方案。多个承运商同时改价需要按新模型重新计算。
[MoonBit 实现](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/price_range.mbt) · [审查样例](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/examples/price-review.json)

**计算区间。** 设原始边从 u 指向 v，询价为 p。在残量图中同时去掉
该边的两个方向，避免把同一条边的反向抵销误当成备选路线。若原流可增加，
需找从 v 返回 u 的最小费用 d，增送一单位的费用变化为 p+d，因此 p≥−d。
若原流可减少，则沿反向边和 u 到 v 的路径改运一单位，得到 p 的上限。
缺少返回路径的一侧只受模型价格上限或下限约束。自环使用零长度返回路径。
算法至多运行四次 Bellman–Ford，时间复杂度 O(VE)，空间复杂度 O(V+E)。

**独立复核。** 已知任意两份可行方案的成本差随所选边的单价呈线性变化，
验证两端的最优性即可覆盖整个区间。在上下界外各一单位价格处，
检查器核对备选流符合原始约束且严格便宜，从而证明区间已不可再扩展。
若端点已到达模型价格边界，该侧证明字段必须为空。整个检查过程按节点和
边线性扫描，无需求解或搜索最短路。备选流用于展示降本空间，更远价格
下的全局最优方案应以相应新模型的求解结果为准。
[独立检查器](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/certificate.mbt) · [区间契约](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/SPEC.md#single-arc-price-certificate)

## 求解方法与完整性

设每条边下界为 l、上界为 u、流量为 f。求解器先将 f 设为 l，
从节点供给中扣除下界造成的净流出，得到还需满足的供需。
增加超级源和超级汇，以增广路径求满足需求的残量流。
需求无法全部发送时，剩余可达节点给出违反容量约束的集合。

可行流随后通过负环消除降低成本。Bellman–Ford 从所有节点的零距离
同时开始，能够发现与供需路径不连通的负费用循环。
每次沿负环增广到至少一条残量边饱和。没有负环时，
距离构成可核查的节点势。所有计算均使用 Int64。

求解器对每份模型限制到 128 个节点与 4,096 条边，边容量至多
1,000,000、费用绝对值至多 1,000,000、节点供给绝对值至多
1,000,000,000。这些限制使聚合成本与平衡计算保持在 Int64 可表示范围内。
默认允许 10,000 次负环消除。预算不足时返回 ResourceLimit。
[模型契约](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/SPEC.md)

## 两类独立证书

最优证书包含每条原始边的 f、节点势 p 和总成本。
检查器核对 l≤f≤u、节点守恒及总成本，并在每条正向残量边上验证
c+p[from]−p[to]≥0，在反向残量边上验证对应负费用条件。
由所有残量环的势差相消，可得没有成本为负的残量环，
因此该可行流已达到当前整数模型的最小成本。

不可行证书给出节点集合 S。检查器直接计算 S 的总供给，
与“所有离开 S 的边上界之和，减去所有进入 S 的边下界之和”比较。
前者严格大于后者，即无法满足守恒。重复、越界节点和不符的汇总值会被拒绝。
两个检查器都直接读取原始模型，不调用优化器。

## 案例与实际结果

| 场景 | 输入要点 | 输出 |
| --- | --- | --- |
| 公开运输算例 | Google OR-Tools 五节点九条边，供给 20、需求 5 与 15 | 成本 150，证书成立 |
| 配额分配 | 两个渠道均有最低发货量、两处需求点 | 成本 10，证书成立 |
| 回收收益模型 | 0→1 费用 −3，1→0 费用 1，容量均为 5 | 两边各流 5，成本 −10 |
| 容量短缺 | 需发送 4，跨割容量仅 2 | 节点集 [0]，required=4，maximum=2 |
| 承运商报价 | 运送 5 单位，直达线路至少运 1、最多运 4，单价 5 | 现有流量 [2, 3, 3, 0]，总成本 19，最优报价闭区间 [3, 8] |

在报价案例中，直达单价降至 2 时，备选流量 [3, 2, 2, 0] 的成本为 12，
沿用原计划则为 13。直达单价涨至 9 时，备选流量 [1, 3, 3, 1] 的成本为
26，沿用原计划则为 27。两次调价都能用返回的具体方案复算差额。

公开运输实例的数值来自 Google Developers，作者场景包含最低配额、
有限容量的负费用循环和容量短缺。
[Google 算例](https://developers.google.com/optimization/flow/mincostflow) · [项目样例](https://github.com/btlqql/moon-flowcert/tree/v0.2.1/examples)

## 复现与验证

使用 MoonBit 1.0.0-rc3 及匹配的 Core、Node.js 22.3 或更高版本。
外部对照另用 Python 3.11 或更高版本和 NetworkX 3.5。

```sh
git clone https://github.com/btlqql/moon-flowcert.git
cd moon-flowcert
git checkout v0.2.1
moon update
moon fmt --check
moon check --target all --deny-warn
moon build --target js --deny-warn
moon test --target js --deny-warn
moon test --target js --release --deny-warn
moon run cmd/main --target js -- examples/transport-google.json
moon run cmd/main --target js -- examples/price-review.json
moon run cmd/main --target js -- examples/audit/dimacs-quote.json
python -m pip install networkx==3.5
python scripts/verify.py
```

验证脚本使用固定种子生成 180 个模型，包含下界、正负费用、
不连通分量、自环、平行边和不可行供需。外部参考采用 NetworkX 3.5
的 network simplex，算法不同于本项目的负环消除。
其中 126 个模型有最优解，54 个具有不可行割。
80 个小模型同时逐个枚举整数边流量，独立核对最优值。

Python 检查器还逐项验证流量、约化费用和割不等式。
每份证书通过文件 CLI 再次复核，已求得的最优成本被篡改后必须遭到拒绝。
报价验证覆盖 118 个具有可行方案和可询价边的随机模型，独立求解了 236 个
端点，复核 78 个相邻越界价格处的低价备选流。对其中 50 个小模型，另将
每个可行整数流与原定方案的成本不等式求交，以枚举方式核对区间的上下界。
118 份篡改端点势的报价证书均被拒绝。以上统计单列固定种子的随机输入，
承运商案例另经枚举核对。

CI 固定 MoonBit 编译器及 Core 为 `1.0.0-rc3+59b6157b9`，核对编译器标识、
源码格式和导出接口。JS、Wasm、Wasm GC 和 Native 分别执行检查、构建与
调试和发布模式测试。15 项 MoonBit 回归测试覆盖边界、自环、证书伪造、
预算耗尽、无替代线路、单点报价区间、越界流量、整数原文和独立复核等情况。
[验证脚本](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/scripts/verify.py) · [结果附件](https://github.com/btlqql/moon-flowcert/releases/download/v0.2.1/verification.json)

## 生态定位、来源与交付

moongraph 提供通用图算法和网络流，ACL 移植包公开非负原始费用
最小费用流。MoonFlowCert 聚焦可转交复核的精确整数证书，
为供需、下界、负费用组合提供完整求解和检查入口。新增报价接口让业务方
可以独立判断单条线路价格变化对一份指定方案的影响，并保留可复核的替代方案。
本次生态检索用于识别相邻职责，最终项目评审由组委会进行。
[moongraph](https://mooncakes.io/docs/moonbitstack/moongraph@0.3.0) · [ACL](https://mooncakes.io/docs/manabeai/ac-library-mbt@0.1.1)

交付包含公共库、JSON 文件工具、DIMACS 输入、五份求解案例和一份独立复核案例、
独立参考验证、四后端 CI 配置、简版和完整 Markdown 材料。
代码、外部算法和测试来源在 THIRD_PARTY.md 中说明，开发使用 AI 辅助。
业务成本、供需与上下界由使用者提供，求解结论针对所输入的确定性模型。
[来源说明](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/THIRD_PARTY.md)
