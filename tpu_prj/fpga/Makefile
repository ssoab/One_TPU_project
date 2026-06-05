# 通用Vivado工程Makefile

# 变量定义
VIVADO      := vivado
VIVADO_OPTS := -mode batch -notrace
# 默认工程
DEFAULT_PROJ := system

# 提取目标工程名称
ifdef p
  PROJ := $(p)
else
  PROJ := $(DEFAULT_PROJ)
endif

# 默认目标 - 创建工程
all: create

# 创建指定工程
create:
	@echo "Creating $(PROJ) project..."
	@if [ ! -f "$(PROJ).tcl" ]; then \
		echo "ERROR: $(PROJ).tcl not found!"; \
		exit 1; \
	fi
	$(VIVADO) $(VIVADO_OPTS) -source $(PROJ).tcl
	@echo "Project $(PROJ) created successfully"

# 打开指定工程
open:
	@echo "Opening $(PROJ) project..."
	@if [ ! -d "$(PROJ)" ]; then \
		echo "ERROR: Project directory $(PROJ) not found!"; \
		exit 1; \
	fi
	$(VIVADO) -mode gui $(PROJ)/$(PROJ).xpr

program:
	$(VIVADO) $(VIVADO_OPTS) -source program.tcl

# 清理指定工程
clean:
	@echo "Cleaning $(PROJ) project..."
	@if [ -d "$(PROJ)" ]; then \
		rm -rf $(PROJ); \
		echo "Removed $(PROJ) directory"; \
	else \
		echo "Project directory $(PROJ) does not exist"; \
	fi
	@rm -rf .Xil
	@rm -f vivado*.jou vivado*.log
	@echo "Clean completed"

# 清理所有工程文件
clean_all:
	@echo "Cleaning all projects..."
	@for f in *.tcl; do \
		proj=`basename $$f .tcl`; \
		if [ -d "$$proj" ]; then \
			echo "Removing $$proj directory"; \
			rm -rf $$proj; \
		fi; \
	done
	@rm -rf .Xil
	@rm -f *.jou *.log *.str *.pb
	@rm -f vivado*.*
	@rm -f webtalk*
	@rm -rf .cache
	@echo "Clean completed"

# 列出可用的工程
list:
	@echo "Available projects:"
	@for f in *.tcl; do \
		echo "  $${f%.tcl}"; \
	done

# 帮助信息
help:
	@echo "Vivado Multi-Project Makefile"
	@echo "============================="
	@echo "使用方法:"
	@echo "  make [p=项目名] [目标]"
	@echo ""
	@echo "可用目标:"
	@echo "  create    : 创建指定工程 (默认)"
	@echo "  open      : 打开指定工程" 
	@echo "  program   : 下载比特流到FPGA"
	@echo "  clean     : 清理指定工程"
	@echo "  clean_all : 清理所有工程"
	@echo "  list      : 列出可用的工程"
	@echo "  help      : 显示帮助信息"
	@echo ""
	@echo "示例:"
	@echo "  make             # 创建默认工程(system)"
	@echo "  make p=tpu       # 创建tpu工程"
	@echo "  make p=tpu open  # 打开tpu工程"
	@echo "  make p=new clean # 清理new工程"

.PHONY: all create open program clean clean_all list help