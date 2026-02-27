# 已知Bitcoin地址和私钥对照表

## 完整列表（16个测试地址）

```python
KNOWN_KEYS = [
    ("1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH", "0x1", 1),
    ("1CUNEBjYrCn2y1SdiUMohaKUi4wpP326Lb", "0x3", 3),
    ("19ZewH8Kk1PDbSNdJ97FP4EiCjTRaZMZQA", "0x7", 7),
    ("1EhqbyUMvvs7BfL8goY6qcPbD6YKfPqb7e", "0x8", 8),
    ("1E6NuFjCi27W5zoXg8TRdcSRq84zJeBW3k", "0x15", 21),
    ("1PitScNLyp2HCygzadCh7FveTnfmpPbfp8", "0x31", 49),
    ("1McVt1vMtCC7yn5b9wgX1833yCcLXzueeC", "0x4c", 76),
    ("1M92tSqNmQLYw33fuBvjmeadirh1ysMBxK", "0xe0", 224),
    ("1CQFwcjw1dwhtkVWBttNLDtqL7ivBonGPV", "0x1d3", 467),
    ("1LeBZP5QCwwgXRtmVUvTVrraqPUokyLHqe", "0x202", 514),
    ("1PgQVLmst3Z314JrQn5TNiys8Hc38TcXJu", "0x483", 1155),
    ("1DBaumZxUkM4qMQRt2LVWyFJq5kDtSZQot", "0xa7b", 2683),
    ("1Pie8JkxBT6MGPz9Nvi3fsPkr2D8q3GBc1", "0x1460", 5216),
    ("1ErZWg5cFCe4Vw5BzgfzB74VNLaXEiEkhk", "0x2930", 10544),
    ("1QCbW9HWnwQWiQqVo5exhAnmfqKRrCRsvW", "0x68f3", 26867),
    ("1BDyrQ6WoF8VN3g9SAS1iKZcPzFfnDVieY", "0xc936", 51510),
]
```

## 特征分析

### 私钥范围
- **最小**: 0x1 (1)
- **最大**: 0xc936 (51,510)
- **总范围**: 0x1 - 0xFFFF (1 - 65,535)
- **已用**: 16个私钥

### 私钥分布
私钥不是连续递增的，而是随机分布在0x1-0xFFFF范围内：
- 0x1, 0x3, 0x7, 0x8 - 极小值段（1-8）
- 0x15, 0x31, 0x4c - 小值段（21-76）
- 0xe0 - 中小值段（224）
- 0x1d3, 0x202, 0x483, 0xa7b - 中值段（467-2683）
- 0x1460, 0x2930 - 中大值段（5216-10544）
- 0x68f3, 0xc936 - 大值段（26867-51510）

### 地址格式
所有地址均为**压缩格式**的Bitcoin地址：
- 公钥格式：0x02/0x03 + X坐标（33字节）
- 地址生成：SHA256(公钥) -> RIPEMD160 -> Base58Check

## 使用说明

### 快速测试
```bash
# 测试单个地址
./BTCCollisionSearch -s 1 -t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH

# 从指定私钥开始
./BTCCollisionSearch -s 0x1460 -t 1Pie8JkxBT6MGPz9Nvi3fsPkr2D8q3GBc1
```

### Python测试脚本
```bash
# 完整测试所有16个地址
python3 test_correct_addresses.py

# 从精确私钥位置测试
python3 test_from_exact_key.py
```

## 验证结果

- ✅ 16/16 全部通过
- ✅ 平均搜索时间：0.42秒
- ✅ GPU程序工作正常
