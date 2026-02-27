# 测试结果报告

## 测试日期
2026年2月27日

## 测试数据
- **地址数量**: 16个
- **私钥范围**: 0x1 - 0xFFFF (1 - 65,535)
- **私钥特点**: 非递增，随机分布

## 测试结果

### 成功率
- **成功**: 16/16 (100%)
- **失败**: 0/16 (0%)
- **平均用时**: 0.42秒

### 详细结果

| # | 地址 | 私钥 (十六进制) | 私钥 (十进制) | 用时 |
|---|------|----------------|---------------|------|
| 1 | 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH | 0x1 | 1 | 0.16s |
| 2 | 1CUNEBjYrCn2y1SdiUMohaKUi4wpP326Lb | 0x3 | 3 | 0.23s |
| 3 | 19ZewH8Kk1PDbSNdJ97FP4EiCjTRaZMZQA | 0x7 | 7 | 0.44s |
| 4 | 1EhqbyUMvvs7BfL8goY6qcPbD6YKfPqb7e | 0x8 | 8 | 0.46s |
| 5 | 1E6NuFjCi27W5zoXg8TRdcSRq84zJeBW3k | 0x15 | 21 | 0.32s |
| 6 | 1PitScNLyp2HCygzadCh7FveTnfmpPbfp8 | 0x31 | 49 | 0.16s |
| 7 | 1McVt1vMtCC7yn5b9wgX1833yCcLXzueeC | 0x4c | 76 | 0.62s |
| 8 | 1M92tSqNmQLYw33fuBvjmeadirh1ysMBxK | 0xe0 | 224 | 0.80s |
| 9 | 1CQFwcjw1dwhtkVWBttNLDtqL7ivBonGPV | 0x1d3 | 467 | 0.24s |
| 10 | 1LeBZP5QCwwgXRtmVUvTVrraqPUokyLHqe | 0x202 | 514 | 0.25s |
| 11 | 1PgQVLmst3Z314JrQn5TNiys8Hc38TcXJu | 0x483 | 1,155 | 0.24s |
| 12 | 1DBaumZxUkM4qMQRt2LVWyFJq5kDtSZQot | 0xa7b | 2,683 | 0.59s |
| 13 | 1Pie8JkxBT6MGPz9Nvi3fsPkr2D8q3GBc1 | 0x1460 | 5,216 | 0.80s |
| 14 | 1ErZWg5cFCe4Vw5BzgfzB74VNLaXEiEkhk | 0x2930 | 10,544 | 0.85s |
| 15 | 1QCbW9HWnwQWiQqVo5exhAnmfqKRrCRsvW | 0x68f3 | 26,867 | 0.21s |
| 16 | 1BDyrQ6WoF8VN3g9SAS1iKZcPzFfnDVieY | 0xc936 | 51,510 | 0.39s |

### 私钥统计
- **最小私钥**: 0x1 (1)
- **最大私钥**: 0xc936 (51,510)
- **私钥列表**: 0x1, 0x3, 0x7, 0x8, 0x15, 0x31, 0x4c, 0xe0, 0x1d3, 0x202, 0x483, 0xa7b, 0x1460, 0x2930, 0x68f3, 0xc936

## 性能分析

### 搜索效率
- 所有私钥均在1秒内找到
- 最快：0.16秒 (私钥 0x1 和 0x31)
- 最慢：0.85秒 (私钥 0x2930)
- GPU成功处理了所有非连续的私钥值

### GPU配置
- **设备**: Apple M1 Pro
- **总线程数**: 65,536
- **每批处理**: 1,048,576个私钥
- **批次大小**: 16 (每线程)

## 结论

✅ **GPU程序工作正常**，成功找到所有16个测试地址对应的私钥
✅ 私钥分布从1到51,510，非连续分布
✅ 平均搜索时间仅0.42秒，性能优秀
✅ 100%成功率，无失败案例
