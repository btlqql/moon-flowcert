# MoonFlowCert 项目申报书

参赛账号为 btlqql，申报版本 0.2.1，主体语言 MoonBit，MIT 开源。

配额分配、运输计划和容量规划都需要在边的上下界约束下满足供需，
并判断总成本是否最小。MoonFlowCert 提供精确整数求解及独立证书校验。
调用方可以保存结果，由另一个应用核对最优性或不可行性。

核心支持多供需节点、下界、负费用、平行边和自环。先寻找满足下界的
可行流，再消除残量网络负环。最优结果带原边流量与节点势，独立检查器
验证守恒和非负约化费用。不可行结果带节点集合及违反的容量不等式。
达到预算上限会返回资源错误。

单条线路的运价审查接收已经排定的最优方案，求出保持
该方案最优的完整整数价格区间。两个端点各附最优性证明。若还能继续调价，
区间外一单位处还附更便宜的备选流。第三方可以独立复核区间及改运方案。
结果适用于单条线路调价，其他单价、供需和配额固定。

0.2.1 增加原始 JSON 文本入口，避免舍入后的数字和重名字段被当作有效输入。
在 MoonBit 1.0.0-rc3 下，新增的 DIMACS 案例用零次负环消除预算复核报价，
改动区间上限会被拒绝，去掉证书后重新求解则返回预算耗尽。

| 可复现任务 | 已验证结果 |
| --- | --- |
| Google 公开五节点运输算例 | 最小成本 150 |
| 带最低配额的分配 | 最小成本 10 |
| 有限容量的负费用循环 | 最小成本 −10 |
| 容量短缺 | 所选节点需流出 4，最大可流出 2 |
| 直达承运商调价 | 原价 5，计划成本 19，最优区间 [3, 8]。改为 2 或 9 时均有节省 1 的可行方案 |

180 个固定种子模型与 NetworkX 3.5 network simplex 对齐，其中 80 个
另经整数流穷举核对。每项结果均通过独立证书检查，CLI 还验证了
证书另存复核与篡改成本的拒绝。核心使用 Int64，支持 128 个节点、
4,096 条边，并对容量、费用和迭代次数设定明确上限。
其中 118 个模型核对了 236 个报价端点及 78 个区间外的改运方案，
50 个小模型通过枚举全部可行整数流独立复核报价区间。

```sh
moon run cmd/main --target js -- examples/price-review.json
moon run cmd/main --target js -- examples/audit/dimacs-quote.json
python -m pip install networkx==3.5
python scripts/verify.py
```

现有 moongraph 提供通用网络流，ACL 移植包提供非负原始费用流。
本项目交付精确整数上下界模型，支持最优、不可行和报价区间三类证书。
算法、外部参考和公开算例的来源保留在 THIRD_PARTY.md。

[GitHub](https://github.com/btlqql/moon-flowcert) · [MoonCakes](https://mooncakes.io/docs/btlqql/moon_flowcert@0.2.1) · [完整申报书](https://github.com/btlqql/moon-flowcert/blob/v0.2.1/docs/proposal-full.md) · [验证报告](https://github.com/btlqql/moon-flowcert/releases/download/v0.2.1/verification.json)
