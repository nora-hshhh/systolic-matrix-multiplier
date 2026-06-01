# Phase Plan

## 背景

网页给出的三个压缩包职责如下：

- `lab8_framework.tar.gz`：加速器基础框架。
- `lab8_flow_fast.tar.gz`：加速器 Verilator 快速仿真框架，内有 `readme.html`。
- `lab8_flow_240721.zip`：示例输入生成与结果检查流程。

当前本地目录和网页包名的对应关系：

- `lab8_framework` 对应 `lab8_framework.tar.gz`。
- `lab8_flow_fast/lab8_flow_fast` 对应 `lab8_flow_fast.tar.gz`。
- `lab8_flow_240721/lab8_flow copy` 对应 `lab8_flow_240721.zip` 的解压内容。

## Phase 0: 现状确认

### 0.1 三个目录分别是干什么的

#### `lab8_framework`

作用：

- 这是最基础的 accelerator Verilog 框架。
- 主要用于实现和调试 `accelerator.v`。
- 里面有基础 testbench、memory model、makefile 和示例输入输出。

典型文件：

- `accelerator.v`
- `mem.v`
- `testbench_top.v`
- `input_mem.csv`
- `makefile`

典型执行：

```bash
cd lab8_framework
make
```

等价于：

```bash
iverilog -o wave testbench_top.v
vvp -n wave
```

输入：

- 当前目录下的 `input_mem.csv`。
- testbench 通过 `$readmemh("input_mem.csv", u_input_mem.mem);` 读取。

输出：

- `wave`
- `wave.vcd`
- `result_mem.csv`

适合用途：

- 做最小功能验证。
- 修改 `accelerator.v` 后快速检查能不能编译、能不能产生结果。

#### `lab8_flow_fast/lab8_flow_fast`

作用：

- 这是 Verilator 快速仿真框架。
- 相比 iverilog，它运行更快，但语法要求更严格。
- 需要 `sim_main.cpp` 作为 C++ wrapper。

典型文件：

- `accelerator.v`
- `mem.v`
- `testbench_top.v`
- `sim_main.cpp`
- `readme.md`
- `readme.html`
- `InputGen.py`
- `CheckResult.py`
- `makefile`

典型执行：

```bash
cd lab8_flow_fast/lab8_flow_fast
make generate_input
make verilator
cp input_mem.csv obj_dir/
cd obj_dir
make -f Vtestbench_top.mk
./Vtestbench_top
```

输入：

- `InputGen.py` 生成 `input_mem.csv` 和 `in.npy`。
- Verilator 可执行文件通常在 `obj_dir` 下运行，所以 `input_mem.csv` 需要复制到 `obj_dir`。

输出：

- `obj_dir/Vtestbench_top`
- `obj_dir/wave.vcd`
- `obj_dir/result_mem.csv`

适合用途：

- 大规模仿真。
- 反复调试 accelerator 时加快仿真速度。
- 检查 Verilog 是否符合更严格的 Verilator 语法。

当前注意点：

- `makefile` 里 `verilator` 目标重复定义了两次。
- `testbench_top.v` 里 `$dumpfile/$dumpvars` 被注释，波形由 `sim_main.cpp` 负责生成。
- 如果 `CheckResult.py` 在上层目录运行，而 Verilator 结果在 `obj_dir/result_mem.csv`，需要统一结果文件路径。

#### `lab8_flow_240721/lab8_flow copy`

作用：

- 这是网页说明里的“示例输入与结果检查”流程。
- 它不是主要 accelerator 框架，也不是 Verilator 快速框架。
- 它的核心价值是告诉我们输入怎么生成、结果怎么检查。

典型文件：

- `InputGen.py`
- `CheckResult.py`
- `in.npy`
- `input_mem.csv`
- `result_mem.csv`
- `accelerator.v`
- `mem.v`
- `testbench_top.v`
- `makefile`

典型执行：

```bash
cd "lab8_flow_240721/lab8_flow copy"
make generate_input
make
make check_result
```

网页要求：

- 生成伪随机输入：

```bash
make generate_input
```

- 运行 accelerator，并让 Verilog 把结果写到 `result_mem.csv`：

```bash
make
```

- 检查结果：

```bash
make check_result
```

- 检查前需要修改 `CheckResult.py`：
  - 注掉第 40 行。
  - 解注第 41 行。

- 清空生成文件：

```bash
make clean
```

适合用途：

- 作为最终输入输出格式的参考。
- 作为结果正确性检查的参考。
- 把它的 `InputGen.py` 和 `CheckResult.py` 逻辑移植或对齐到自己的实现目录。

### 0.2 输入数据排布要求

网页给出的起始输入排布是最终约束：

- `input_mem.csv` 由 `make generate_input` 生成。
- 输入包含两个 `512 x 512` 的 `INT8` 矩阵。
- 每个 memory 地址存 `512/8` 相关布局中的 8 个 INT8，通常对应 64-bit 数据宽度。
- 第一个矩阵从 input memory 起始位置开始。
- 第二个矩阵从地址 `23'd32768` 开始。

也就是说：

- 第一个矩阵占用 `512 * 512 / 8 = 32768` 个地址。
- 第二个矩阵从地址 `32768` 开始，继续占用 `32768` 个地址。
- 输入总量对应 `65536` 个 64-bit memory word。

注意：

- `Input Memory` 与 `Result Memory` 的内部中间排布可以自己决定。
- 但是起始输入必须兼容 `make generate_input`。
- 最终输出必须兼容 `make check_result`。
- 中间如果需要重新排布，可以用 C++ 或 Python 软件程序辅助生成中间文件。

### 0.3 两条主要仿真路径

#### 路径 A：iverilog 基础仿真

推荐工作目录：

- `lab8_framework`

执行：

```bash
cd lab8_framework
make
```

输入：

- `input_mem.csv`
- `testbench_top.v`
- `accelerator.v`
- `mem.v`

输出：

- `wave`
- `wave.vcd`
- `result_mem.csv`

特点：

- 简单。
- 适合先让功能跑起来。
- 不负责网页示例里的完整输入生成和结果检查，除非手动移植 `InputGen.py` 和 `CheckResult.py`。

#### 路径 B：Verilator 快速仿真

推荐工作目录：

- `lab8_flow_fast/lab8_flow_fast`

执行：

```bash
cd lab8_flow_fast/lab8_flow_fast
make generate_input
make verilator
cp input_mem.csv obj_dir/
cd obj_dir
make -f Vtestbench_top.mk
./Vtestbench_top
```

输入：

- `input_mem.csv`
- `in.npy`
- `testbench_top.v`
- `accelerator.v`
- `mem.v`
- `sim_main.cpp`

输出：

- `obj_dir/Vtestbench_top`
- `obj_dir/wave.vcd`
- `obj_dir/result_mem.csv`

特点：

- 快。
- 更严格。
- 适合最终大量仿真。
- 需要注意 `obj_dir` 的输入复制和输出路径。

### 0.4 当前优先级

1. 以网页要求为准，确认最终采用哪个目录作为主工作目录。
2. 把 `lab8_flow_240721` 的输入生成和结果检查规则作为验收标准。
3. 在 `lab8_framework` 或 `lab8_flow_fast` 中实现 accelerator。
4. 让 `result_mem.csv` 能被 `CheckResult.py` 正确检查。
5. 再清理 makefile、README 和 Verilator 路径问题。

## Phase 1: 基线仿真跑通

目标：

- 使用现有 `makefile` 跑通 iverilog 基线流程。
- 确认 `input_mem.csv` 能被 testbench 正确读入。
- 确认 `result_mem.csv` 能由 Verilog testbench 写出。

验收条件：

- `make` 能完成。
- `wave.vcd` 和 `result_mem.csv` 能生成。

## Phase 2: 示例输入与检查流程对齐

目标：

- 以 `lab8_flow_240721` 中的 `make generate_input` 和 `make check_result` 为标准。
- 明确 `CheckResult.py` 第 40、41 行切换的含义。
- 确认最终 `result_mem.csv` 的格式满足检查脚本。

验收条件：

- `make generate_input` 能生成符合网页说明的两个 `512 x 512` INT8 矩阵。
- `make check_result` 能读取 accelerator 输出并计算 loss。

## Phase 3: Verilator 快速仿真整理

目标：

- 修正重复的 `verilator` makefile 目标。
- 明确 `obj_dir` 输入复制和结果输出路径。
- 更新 README，使 Verilator 流程可以直接复现。

验收条件：

- 从干净目录开始，可以完成输入生成、Verilator 编译、构建、运行和结果输出。

## Phase 4: Accelerator 功能实现

目标：

- 在 `accelerator.v` 中实现矩阵相关计算。
- 按 testbench 接口读取 input memory。
- 将最终结果写入 result memory，并由 testbench 导出 `result_mem.csv`。

验收条件：

- 仿真能正常结束。
- `done` 能拉起。
- `result_mem.csv` 不是全零或未初始化数据。
- `make check_result` 的误差符合要求。

## Phase 5: 适配结果检查脚本

目标：

- 将 `CheckResult.py` 适配到当前 accelerator 的 32-bit 输出格式。
- 当前 accelerator 输出格式为：
  - 每个 `result_mem` 地址是 64-bit。
  - 高 32-bit 存 `C[i][j]`。
  - 低 32-bit 存 `C[i][j+1]`。
  - 地址映射为 `result_mem[i * 256 + j / 2]`。
- 原始 `CheckResult.py` 按 INT8 读取结果，不适合矩阵乘法结果，需要改成 signed INT32 读取。

具体操作：

1. 读取 `input_mem.csv`，恢复两个输入矩阵：
   - `A = input[0:512, :]`
   - `B = input[512:1024, :]`

2. 使用 numpy 计算黄金结果：

```python
correct_result = np.matrix(A).astype(int) * np.matrix(B).astype(int)
```

3. 新增读取 32-bit result memory 的函数：
   - 每行读取 16 个 hex 字符。
   - 前 8 个 hex 字符转换成 signed INT32。
   - 后 8 个 hex 字符转换成 signed INT32。
   - 还原为 `512 x 512` 的结果矩阵。

4. 比较 accelerator 输出与黄金结果：
   - 输出 `loss`
   - 输出 `relative_loss`
   - 输出 pass/fail 结论

5. 优先修改 `lab8_flow_fast/lab8_flow_fast/CheckResult.py`：
   - 因为完整 512x512 朴素仿真更适合用 Verilator 跑。
   - `lab8_flow_240721` 保持为参考示例，不作为主实现目录。

验收条件：

- `CheckResult.py` 能正确读取当前 `result_mem.csv` 的 32-bit 打包格式。
- 能从 `input_mem.csv` 和 `in.npy` 还原输入矩阵。
- 能计算 `correct_result = A x B`。
- 能比较 `result_array` 和 `correct_result`。
- 在 accelerator 输出正确时，`loss` 为 0 或符合允许误差。
