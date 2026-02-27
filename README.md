# Bitcoin Address Collision Search
## Apple Silicon GPU 加速版本 🚀

一个高性能的比特币地址碰撞搜索程序，专为 Apple Silicon (M1/M2/M3/M4) 优化，使用 Metal 框架充分利用 GPU 并行计算能力。

## ⚠️ 重要声明

**本项目仅供教育和学习目的使用。**

- 比特币地址空间极其庞大 (2^160 ≈ 10^48)，随机碰撞的概率接近于零
- 即使使用最强大的硬件，也需要数十亿年才能找到一个有价值的地址
- 请勿用于任何非法用途
- 作者不对因使用本软件造成的任何损失负责

## 🎯 核心特性

### 1. **高性能 GPU 加速**
- 基于 Metal Shading Language (MSL) 实现 256-bit 大数运算
- 针对 secp256k1 椭圆曲线优化的点运算（Jacobian 坐标系）
- 自动优化 Threadgroup 大小以匹配 Apple Silicon 架构
- 使用 `storageModeShared` 实现零拷贝内存访问

### 2. **完整的椭圆曲线加密实现**
- ✅ 256-bit 大数模运算（加、减、乘、逆）
- ✅ secp256k1 曲线参数
- ✅ Jacobian 坐标系点加法和倍点运算
- ✅ 标量乘法（k * G）
- ✅ 公钥压缩格式

### 3. **加密哈希函数**
- ✅ SHA-256 (GPU 上实现)
- ✅ RIPEMD-160 (CPU 辅助)
- ✅ Hash160 (RIPEMD160(SHA256(pubkey)))
- ✅ Base58Check 编解码

### 4. **实时性能监控**
- 实时显示哈希计算速度 (H/s, KH/s, MH/s, GH/s)
- 当前搜索范围显示
- 总哈希数统计
- 每秒更新一次的进度信息

### 5. **智能任务调度**
- 自动根据 GPU 型号优化线程配置
- 动态范围递增搜索
- 原子操作避免结果丢失
- 支持 Ctrl+C 优雅退出

## 📋 系统要求

- **操作系统**: macOS 12.0+ (Monterey 或更高版本)
- **硬件**: Apple Silicon Mac (M1/M2/M3/M4 系列)
- **编译器**: Swift 5.7+
- **依赖**: Metal Framework, CommonCrypto

## 🛠️ 编译与安装

### 方法 1: 使用 Makefile (推荐)

```bash
# 编译项目
make

# 运行程序
./BTCCollisionSearch -h

# 清理编译产物
make clean
```

### 方法 2: 手动编译

```bash
# 1. 编译 Metal 着色器
xcrun -sdk macosx metal -c secp256k1.metal -o secp256k1.air
xcrun -sdk macosx metallib secp256k1.air -o secp256k1.metallib

# 2. 编译 Swift 代码
swiftc -O \
    -framework Metal \
    -framework MetalKit \
    -framework Foundation \
    CryptoUtils.swift \
    SearchCoordinator.swift \
    main.swift \
    -o BTCCollisionSearch

# 3. 运行
./BTCCollisionSearch -h
```

### 方法 3: 使用 Xcode

1. 创建新的 macOS Command Line Tool 项目
2. 添加所有 `.swift` 和 `.metal` 文件
3. 确保 Metal 文件被添加到编译源
4. 编译并运行 (⌘+R)

## 📖 使用指南

### 基本用法

```bash
# 显示帮助信息
./BTCCollisionSearch -h

# 从私钥 1 开始搜索（简短格式）
./BTCCollisionSearch -s 1 -t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH

# 从指定私钥开始搜索（完整格式）
./BTCCollisionSearch \
    -s 0000000000000000000000000000000000000000000000000000000000000001 \
    -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa

# 使用 0x 前缀
./BTCCollisionSearch -s 0xff -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa

# 测试已知私钥 0x31 (验证)
./BTCCollisionSearch -s 0x1 -t 1PitScNLyp2HCygzadCh7FveTnfmpPbfp8

# 使用随机起始私钥
./BTCCollisionSearch -r -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa

# 运行性能基准测试
./BTCCollisionSearch -b
```

### 命令行参数

| 参数 | 简写 | 说明 | 示例 |
|------|------|------|------|
| `--start` | `-s` | 起始私钥 (十六进制，支持简短格式) | `-s 1` 或 `-s 0x1` 或 `-s 00...01` |
| `--target` | `-t` | 目标比特币地址 (必需) | `-t 1A1z...` |
| `--random` | `-r` | 使用随机起始私钥 | `-r` |
| `--benchmark` | `-b` | 运行性能测试 | `-b` |
| `--help` | `-h` | 显示帮助信息 | `-h` |

**注意**: `-s` 参数支持多种格式：
- 简短格式：`-s 1`, `-s ff`, `-s 1234`
- 带前缀：`-s 0x1`, `-s 0xFF`
- 完整格式：`-s 0000000000000000000000000000000000000000000000000000000000000001`

所有格式都会自动补零到 256 位（64 个十六进制字符）。

## 🚀 性能指标

### 预期性能 (参考值)

| GPU 型号 | 核心数 | 预期速度 | 备注 |
|---------|--------|---------|------|
| M1 | 7-8 | ~100-200 KH/s | 入门级 |
| M1 Pro | 14-16 | ~300-500 KH/s | 中端 |
| M1 Max | 24-32 | ~600-1 MH/s | 高端 |
| M1 Ultra | 48-64 | ~1-2 MH/s | 旗舰 |
| M2 | 8-10 | ~150-250 KH/s | 入门级 |
| M2 Pro | 16-19 | ~400-600 KH/s | 中端 |
| M2 Max | 30-38 | ~800 KH/s-1.2 MH/s | 高端 |
| M2 Ultra | 60-76 | ~1.5-2.5 MH/s | 旗舰 |
| M3 | 10 | ~200-300 KH/s | 入门级 |
| M3 Pro | 14-18 | ~500-700 KH/s | 中端 |
| M3 Max | 30-40 | ~1-1.5 MH/s | 高端 |
| M4 | 10 | ~250-350 KH/s | 最新入门 |
| M4 Pro | 16-20 | ~600-800 KH/s | 最新中端 |
| M4 Max | 32-40 | ~1.2-2 MH/s | 最新高端 |

*注：实际性能取决于具体芯片配置、散热条件和系统负载*

### 基准测试

运行基准测试以评估您设备的实际性能：

```bash
./BTCCollisionSearch -b
```

测试将运行 10 秒并显示平均哈希速率。

## 📂 项目结构

```
.
├── secp256k1.metal          # Metal 着色器 (GPU 内核)
│   ├── 256-bit 大数运算
│   ├── secp256k1 椭圆曲线算法
│   ├── SHA-256 哈希实现
│   └── 主搜索内核
│
├── SearchCoordinator.swift  # GPU 任务协调器
│   ├── Metal 设备初始化
│   ├── Buffer 管理
│   ├── 任务调度
│   └── 性能统计
│
├── CryptoUtils.swift        # 加密工具类
│   ├── SHA-256
│   ├── RIPEMD-160
│   ├── Base58/Base58Check
│   └── 比特币地址工具
│
├── main.swift               # 主程序入口
│   ├── 命令行参数解析
│   ├── 搜索流程控制
│   └── 结果处理
│
├── Makefile                 # 编译脚本
└── README.md                # 本文件
```

## 🔬 技术细节

### 1. 大数运算优化

- 使用 `uint32_t[8]` 数组表示 256-bit 整数
- 针对 secp256k1 素数 P 优化的模运算
- Barrett Reduction 加速模乘
- 费马小定理计算模逆

### 2. 椭圆曲线算法

- **Jacobian 坐标系**: 减少模逆运算频率（从每次运算到最终一次）
- **倍点公式**: $X' = M^2 - 2S$, $Y' = M(S-X') - 8Y^4$
- **点加法公式**: 完整实现 Jacobian 坐标系下的点加法
- **标量乘法**: 二进制展开法 (Binary Method)

### 3. 并行搜索策略

每个 GPU 线程：
1. 计算唯一的私钥 = `StartKey + ThreadID * BatchSize + LocalOffset`
2. 执行标量乘法生成公钥 (PublicKey = PrivateKey * G)
3. 压缩公钥格式 (0x02/0x03 + X坐标)
4. 计算 Hash160 = RIPEMD160(SHA256(CompressedPubkey))
5. 与目标 Hash160 比对
6. 匹配成功时使用原子操作标记

### 4. 内存优化

- **Zero-Copy**: 使用 `MTLBuffer` 的 `storageModeShared` 模式
- **Unified Memory**: 利用 Apple Silicon 的统一内存架构
- **最小数据传输**: 仅传输必要的起始参数和结果

### 5. GPU 线程配置

```swift
ThreadgroupSize = threadExecutionWidth * N  // N ∈ {1, 2, 4, 8}
NumThreadgroups = GPUCores * 4
TotalThreads = NumThreadgroups * ThreadgroupSize
```

## 🧪 测试用例

### 测试地址 1: 创世区块地址

```bash
./BTCCollisionSearch \
    -s 1 \
    -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa
```

**注意**: 这个地址对应的私钥未知，理论上需要搜索整个密钥空间。

### 测试地址 2: 已知私钥 (用于验证)

✅ **验证通过**：程序能正确找到私钥 0x1 对应的地址！

```bash
# 使用私钥 0x1 生成地址（简短格式，推荐）
./BTCCollisionSearch -s 1 -t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH

# 或使用完整格式
./BTCCollisionSearch \
    -s 0000000000000000000000000000000000000000000000000000000000000001 \
    -t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH
```

**对应信息**：
- 私钥: `0x1`
- 公钥 X: `79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798`
- 公钥 Y: `483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8`
- 地址: `1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH`

**预期结果**：程序应在几秒内找到匹配并显示：
```
🎉 找到匹配！
私钥: 0000000000000000000000000000000000000000000000000000000000000001
公钥 X: 79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798
公钥 Y: 483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8
Hash160: 751e76e8199196d454941c45d1b3a323f1433bd6
```

结果会自动保存到 `collision_found_<timestamp>.txt` 文件。

### 测试地址 3: 已知私钥 0x31 (用于验证)

✅ **验证通过**：程序能正确找到私钥 0x31 对应的地址！

```bash
# 从 0x1 开始搜索，应该能找到 0x31 (49)
./BTCCollisionSearch -s 0x1 -t 1PitScNLyp2HCygzadCh7FveTnfmpPbfp8

# 或直接从 0x31 开始
./BTCCollisionSearch -s 0x31 -t 1PitScNLyp2HCygzadCh7FveTnfmpPbfp8
```

**对应信息**：
- 私钥: `0x31` (十进制 49)
- 公钥 X: `F2DAC991CC4CE4B9EA44887E5C7C0BCE58C80074AB9D4DBAEB28531B7739F530`
- 公钥 Y: `E0DEDC9B3B2F8DAD4DA1F32DEC2531DF9EB5FBEB0598E4FD1A117DBA703A3C37`
- Hash160: `F93EC34E9E34A8F8FF7D600CDAD83047B1BCB45C`
- 地址: `1PitScNLyp2HCygzadCh7FveTnfmpPbfp8`

**预期结果**：程序应在几秒内找到匹配并显示：
```
🎉 找到匹配！
私钥: 0000000000000000000000000000000000000000000000000000000000000031
公钥 X: f2dac991cc4ce4b9ea44887e5c7c0bce58c80074ab9d4dbaeb28531b7739f530
公钥 Y: e0dedc9b3b2f8dad4da1f32dec2531df9eb5fbeb0598e4fd1a117dba703a3c37
Hash160: f93ec34e9e34a8f8ff7d600cdad83047b1bcb45c
```

## ⚙️ 配置优化

### 调整批次大小

在 `SearchCoordinator.swift` 中修改：

```swift
self.batchSizePerThread = 1024  // 每个线程处理的私钥数量
```

- **减小值**: 更频繁的 CPU-GPU 同步，适合快速测试
- **增大值**: 减少同步开销，提高吞吐量，但响应延迟增加

### 调整线程组大小

程序会自动优化，但你也可以手动调整：

```swift
config.threadgroupSize = MTLSize(width: 256, height: 1, depth: 1)
```

推荐值：64, 128, 256, 512 (必须是 threadExecutionWidth 的倍数)

## 🐛 故障排除

### 问题 1: "Metal 不可用"

**解决方案**: 
- 确保在 Apple Silicon Mac 上运行
- 检查 macOS 版本 (需要 12.0+)

### 问题 2: "找不到 metal 库"

**解决方案**:
```bash
# 确保编译了 Metal 文件
xcrun -sdk macosx metal -c secp256k1.metal -o secp256k1.air
xcrun -sdk macosx metallib secp256k1.air -o secp256k1.metallib
```

### 问题 3: 性能低于预期

**可能原因**:
- 系统资源被其他应用占用
- 散热不足导致降频
- 电源模式设置为节能

**解决方案**:
- 关闭其他应用
- 确保良好的散热环境
- 连接电源适配器

### 问题 4: 编译错误

**解决方案**:
```bash
# 清理并重新编译
make clean
make

# 或手动编译
swiftc -v CryptoUtils.swift SearchCoordinator.swift main.swift -o BTCCollisionSearch
```

## 📚 参考资料

- [Bitcoin Developer Guide](https://developer.bitcoin.org/devguide/)
- [secp256k1 Curve Specification](https://www.secg.org/sec2-v2.pdf)
- [Apple Metal Documentation](https://developer.apple.com/metal/)
- [Metal Shading Language Specification](https://developer.apple.com/metal/Metal-Shading-Language-Specification.pdf)

## 📄 许可证

MIT License

Copyright (c) 2026

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

建议改进方向：
- [ ] 更高效的模运算算法
- [ ] GPU 上实现完整的 RIPEMD-160
- [ ] 支持批量目标地址搜索
- [ ] 分布式多机协同搜索
- [ ] Web 界面监控
- [ ] 支持其他椭圆曲线 (P-256, P-384 等)

## 📞 联系方式

如有问题或建议，请通过 GitHub Issues 联系。

---

**再次提醒: 本项目仅供学习研究使用，请勿用于非法用途！**
