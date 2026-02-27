# 测试脚本使用指南

本目录包含完整的测试脚本，用于验证 Bitcoin Address Collision Search 程序的功能。

## 📋 测试脚本列表

### 1. `quick_test.py` - 快速测试（推荐先运行）

快速测试前5个地址，验证程序基本功能。

```bash
python3 quick_test.py
```

**预期时间**: 约 1-5 分钟  
**用途**: 快速验证程序是否正常工作

---

### 2. `test_all_addresses.py` - 完整测试

测试所有16个地址，生成详细报告。

```bash
python3 test_all_addresses.py
```

**预期时间**: 约 10-30 分钟（取决于私钥位置）  
**输出文件**:
- `test_report_YYYYMMDD_HHMMSS.txt` - 详细测试报告
- `known_private_keys.txt` - 已找到的私钥列表

**特性**:
- 从私钥 0x1 开始搜索每个地址
- 记录每个地址对应的实际私钥
- 统计成功率和耗时
- 自动生成报告

---

### 3. `diagnose_search.py` - 诊断测试

测试特定的已知私钥，验证程序逻辑。

```bash
python3 diagnose_search.py
```

**用途**: 开发调试，验证搜索逻辑正确性

---

### 4. `quick_test_addresses.py` - 原快速测试

测试已知私钥的地址（0x1, 0x31等）。

```bash
python3 quick_test_addresses.py
```

---

## 🚀 推荐测试流程

### 第一次测试

```bash
# 1. 快速测试（1-5分钟）
python3 quick_test.py

# 2. 如果通过，运行完整测试（10-30分钟）
python3 test_all_addresses.py
```

### 验证修改后的程序

```bash
# 编译程序
make clean && make

# 运行快速测试
python3 quick_test.py
```

---

## 📊 测试结果示例

### 成功的测试输出

```
✅ 找到: 0x1 (0.26秒)
✅ 找到: 0x2 (0.21秒)
✅ 找到: 0x7 (0.18秒)
```

### 完整测试报告

```
详细结果表
======================================================================
序号 地址                                私钥          用时(秒)  
----------------------------------------------------------------------
1    1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH 0x1           0.26      
2    1CUNEBjYrCn2y1SdiUMohaKUi4wpP326Lb 0x2           0.21      
3    19ZewH8Kk1PDbSNdJ97FP4EiCjTRaZMZQA 0x7           0.18      
...
```

---

## ⚙️ 配置选项

### 修改超时时间

编辑脚本中的 `timeout` 参数：

```python
# quick_test.py
found, key, elapsed = test_address(address, timeout=60)  # 60秒

# test_all_addresses.py
found, private_key, elapsed = test_address(i, address, timeout=120)  # 120秒
```

### 修改测试地址

编辑脚本中的 `TEST_ADDRESSES` 列表：

```python
TEST_ADDRESSES = [
    "你的地址1",
    "你的地址2",
    # ...
]
```

---

## 🐛 故障排除

### 问题: 所有测试超时

**原因**: 
- GPU 性能不足
- batchSizePerThread 设置太大

**解决方案**:
```swift
// 编辑 SearchCoordinator.swift
self.batchSizePerThread = 16  // 从 1024 减小到 16
```

### 问题: 找到错误的私钥

**原因**: 
- 提供的地址本身对应其他私钥
- 存在碰撞（极其罕见）

**解决方案**:
1. 使用 `./BTCCollisionSearch -s <私钥> -t <地址>` 直接验证
2. 检查地址是否正确

### 问题: 程序崩溃

**原因**: 
- Metal 库加载失败
- GPU 内存不足

**解决方案**:
```bash
# 重新编译
make clean && make

# 检查 Metal 库
ls -l secp256k1.metallib
```

---

## 📈 性能优化建议

### 当前配置（推荐）

```swift
batchSizePerThread = 16          // 每个线程处理16个私钥
totalThreads = 65536             // M1 Pro 约 65536个线程
每批处理: 1,048,576 个私钥      // 约 1M 个/批次
```

### 针对不同 GPU 的调整

| GPU 型号 | batchSizePerThread | 预期速度 |
|---------|-------------------|---------|
| M1 (8核) | 8-16 | ~100 KH/s |
| M1 Pro (14核) | 16-32 | ~200-400 KH/s |
| M1 Max (32核) | 32-64 | ~500 KH/s - 1 MH/s |
| M2/M3/M4 | 16-32 | ~200-500 KH/s |

调整方法:
```swift
// SearchCoordinator.swift, line 49
self.batchSizePerThread = 16  // 根据GPU调整
```

---

## 💡 使用技巧

### 1. 批量测试多个地址

创建地址列表文件 `addresses.txt`:
```
1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH
1CUNEBjYrCn2y1SdiUMohaKUi4wpP326Lb
...
```

然后运行:
```bash
while read addr; do
    ./BTCCollisionSearch -s 1 -t "$addr"
done < addresses.txt
```

### 2. 后台运行长时间测试

```bash
nohup python3 test_all_addresses.py > test.log 2>&1 &
```

查看进度:
```bash
tail -f test.log
```

### 3. 只测试特定范围

```bash
# 测试私钥 0x1 到 0x100
./BTCCollisionSearch -s 0x1 -t <地址>
# 手动停止在0x100附近
```

---

## 📞 获取帮助

如果测试遇到问题:

1. 查看程序帮助: `./BTCCollisionSearch -h`
2. 运行基准测试: `./BTCCollisionSearch -b`
3. 检查 GPU 状态: `活动监视器 > GPU 历史记录`
4. 查看编译警告: `make clean && make`

---

## ✅ 测试检查清单

运行测试前确认:

- [ ] 程序已编译: `make`
- [ ] Metal 库存在: `ls secp256k1.metallib`
- [ ] Python 3 可用: `python3 --version`
- [ ] 有足够磁盘空间（报告文件）
- [ ] GPU 未被其他程序占用
- [ ] 系统连接电源（避免节能模式）

---

生成时间: 2026-02-27
版本: 1.0
