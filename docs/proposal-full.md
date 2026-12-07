# MoonFlowCert 完整项目申报书

项目版本为 0.1.0，参赛账号 btlqql，主要实现语言 MoonBit，
源码采用 MIT 许可证。
[GitHub 仓库](https://github.com/btlqql/moon-flowcert) · [MoonCakes 包](https://mooncakes.io/docs/btlqql/moon_flowcert@0.1.0)

## 使用对象与需求

运维与业务系统在分配容量、采购运输或设置渠道最低配额时，需要同时满足
供给、需求、容量上限和最低供货约束。业务方还需要解释某份计划为何可行，
为何已达到所设模型的最小成本，或者哪个集合的供需无法满足。
结果的复核可以发生在一个独立系统中，因此检查器只依赖模型和证书。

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
无效输入、运行预算耗尽和证书不成立有各自的响应和退出状态。
[普通使用入口](https://github.com/btlqql/moon-flowcert/blob/v0.1.0/README.md)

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
[模型契约](https://github.com/btlqql/moon-flowcert/blob/v0.1.0/SPEC.md)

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

公开运输实例的数值来自 Google Developers，作者场景包含最低配额、
有限容量的负费用循环和容量短缺。
[Google 算例](https://developers.google.com/optimization/flow/mincostflow) · [项目样例](https://github.com/btlqql/moon-flowcert/tree/v0.1.0/examples)

## 复现与验证

```sh
git clone https://github.com/btlqql/moon-flowcert.git
cd moon-flowcert
git checkout v0.1.0
moon test --target js --deny-warn
moon run cmd/main --target js -- examples/transport-google.json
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
6 项 MoonBit 回归测试覆盖下界、负自环、输入不变性、证书伪造、
Int64 边界、DIMACS 和预算耗尽。
[验证脚本](https://github.com/btlqql/moon-flowcert/blob/v0.1.0/scripts/verify.py) · [结果附件](https://github.com/btlqql/moon-flowcert/releases/download/v0.1.0/verification.json)

## 生态定位、来源与交付

moongraph 提供通用图算法和网络流，ACL 移植包公开非负原始费用
最小费用流。MoonFlowCert 聚焦可转交复核的精确整数证书，
为供需、下界、负费用组合提供完整求解和检查入口。
本次生态检索用于识别相邻职责，最终项目评审由组委会进行。
[moongraph](https://mooncakes.io/docs/moonbitstack/moongraph@0.3.0) · [ACL](https://mooncakes.io/docs/manabeai/ac-library-mbt@0.1.0)

交付包含公共库、JSON 文件工具、DIMACS 输入、四份案例、
独立参考验证、四后端 CI 配置、简版和完整 Markdown 材料。
代码、外部算法和测试来源在 THIRD_PARTY.md 中说明，开发使用 AI 辅助。
业务成本、供需与上下界由使用者提供，求解结论针对所输入的确定性模型。
[来源说明](https://github.com/btlqql/moon-flowcert/blob/v0.1.0/THIRD_PARTY.md)
