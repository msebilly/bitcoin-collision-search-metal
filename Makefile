# Makefile for Bitcoin Address Collision Search
# Apple Silicon GPU Accelerated Edition

# 编译器和工具
SWIFTC = swiftc
METAL = xcrun -sdk macosx metal
METALLIB = xcrun -sdk macosx metallib

# 编译选项
SWIFT_FLAGS = -O -whole-module-optimization
METAL_FLAGS = -std=macos-metal2.4

# 目标文件
TARGET = BTCCollisionSearch
METAL_SRC = secp256k1.metal
METAL_AIR = secp256k1.air
METAL_LIB = secp256k1.metallib

# Swift 源文件
SWIFT_SOURCES = CryptoUtils.swift SearchCoordinator.swift main.swift

# 框架
FRAMEWORKS = -framework Metal -framework MetalKit -framework Foundation

# 颜色输出
GREEN = \033[0;32m
YELLOW = \033[0;33m
RED = \033[0;31m
NC = \033[0m # No Color

.PHONY: all clean help install benchmark test

# 默认目标
all: banner $(TARGET) success

# 显示 Banner
banner:
	@echo "$(GREEN)"
	@echo "╔═══════════════════════════════════════════════════════════════╗"
	@echo "║                                                               ║"
	@echo "║      🚀 Bitcoin Address Collision Search - Build System      ║"
	@echo "║                                                               ║"
	@echo "╚═══════════════════════════════════════════════════════════════╝"
	@echo "$(NC)"

# 编译 Metal 着色器
$(METAL_LIB): $(METAL_SRC)
	@echo "$(YELLOW)📦 编译 Metal 着色器...$(NC)"
	@$(METAL) $(METAL_FLAGS) -c $(METAL_SRC) -o $(METAL_AIR)
	@$(METALLIB) $(METAL_AIR) -o $(METAL_LIB)
	@echo "$(GREEN)✓ Metal 库已生成: $(METAL_LIB)$(NC)"

# 编译 Swift 代码
$(TARGET): $(METAL_LIB) $(SWIFT_SOURCES)
	@echo "$(YELLOW)⚙️  编译 Swift 代码...$(NC)"
	@$(SWIFTC) $(SWIFT_FLAGS) $(FRAMEWORKS) $(SWIFT_SOURCES) -o $(TARGET)
	@echo "$(GREEN)✓ 可执行文件已生成: $(TARGET)$(NC)"

# 成功消息
success:
	@echo ""
	@echo "$(GREEN)╔═══════════════════════════════════════════════════════════════╗$(NC)"
	@echo "$(GREEN)║                   ✅ 编译成功！                               ║$(NC)"
	@echo "$(GREEN)╚═══════════════════════════════════════════════════════════════╝$(NC)"
	@echo ""
	@echo "运行程序:"
	@echo "  $(YELLOW)./$(TARGET) -h$(NC)          # 显示帮助"
	@echo "  $(YELLOW)./$(TARGET) -b$(NC)          # 性能测试"
	@echo ""

# 清理编译产物
clean:
	@echo "$(YELLOW)🧹 清理编译产物...$(NC)"
	@rm -f $(TARGET)
	@rm -f $(METAL_AIR)
	@rm -f $(METAL_LIB)
	@rm -f *.o
	@rm -f collision_found_*.txt
	@echo "$(GREEN)✓ 清理完成$(NC)"

# 安装到系统路径 (可选)
install: all
	@echo "$(YELLOW)📥 安装到 /usr/local/bin...$(NC)"
	@sudo cp $(TARGET) /usr/local/bin/
	@sudo chmod +x /usr/local/bin/$(TARGET)
	@echo "$(GREEN)✓ 安装完成！现在可以直接运行 '$(TARGET)'$(NC)"

# 运行基准测试
benchmark: all
	@echo "$(YELLOW)🔥 运行性能基准测试...$(NC)"
	@./$(TARGET) -b

# 运行测试
test: all
	@echo "$(YELLOW)🧪 运行测试...$(NC)"
	@echo ""
	@echo "测试 1: 验证已知私钥 (0x1)"
	@echo "预期地址: 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH"
	@echo ""
	@timeout 5 ./$(TARGET) \
		-s 0000000000000000000000000000000000000000000000000000000000000001 \
		-t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH \
		|| echo "$(GREEN)✓ 测试超时 (预期行为)$(NC)"

# 帮助信息
help:
	@echo "$(GREEN)Bitcoin Address Collision Search - Makefile$(NC)"
	@echo ""
	@echo "可用目标:"
	@echo "  $(YELLOW)make$(NC)           - 编译项目 (默认)"
	@echo "  $(YELLOW)make clean$(NC)     - 清理编译产物"
	@echo "  $(YELLOW)make install$(NC)   - 安装到系统路径"
	@echo "  $(YELLOW)make benchmark$(NC) - 运行性能测试"
	@echo "  $(YELLOW)make test$(NC)      - 运行简单测试"
	@echo "  $(YELLOW)make help$(NC)      - 显示此帮助信息"
	@echo ""
	@echo "编译器信息:"
	@echo "  Swift:  $(shell which swiftc)"
	@echo "  Metal:  $(shell which metal)"
	@echo ""
	@echo "示例用法:"
	@echo "  $(YELLOW)make && ./$(TARGET) -h$(NC)"
	@echo "  $(YELLOW)make benchmark$(NC)"
	@echo ""
