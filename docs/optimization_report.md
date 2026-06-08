# Lab8 矩阵乘加速器优化记录

本文档用于记录 Lab8 加速器的当前状态、已经完成的优化、后续优化思路以及测试结果。后续每完成一个优化版本，都继续在本文档中追加。

## 评分目标理解

课程要求中，计算功能正确占主要比例。在功能正确的前提下，综合得分大致由以下因素共同决定：

```text
Score = exp(NMSE / C0) * power * area^2 * time
```

其中：

- `NMSE` 是归一化均方误差。
- 精确 INT32 计算时，`NMSE = 0`，误差项为 1。
- `power` 是功耗。
- `area` 是 accelerator 的面积，并且公式中是 `area^2`，面积惩罚很重。
- `time` 是从 `comp_enb` 下降沿到 `busyb` 上升沿的延迟。
- 课程说明中，Top Controller、Input Memory、Result/Data Memory 不计入最终 PPA，最终主要看 accelerator。

因此优化不能只追求最大并行度。并行度提高会降低时间，但也会增加面积和功耗。最终需要做不同版本的 sweep，比较 `NMSE / area / power / time / score`。

## 当前稳定基线

当前 main 分支已经完成一个可通过的精确计算版本。

### 已完成提交

```text
aaa2a2a Make WSL Verilator flow pass
5afbf0b Add matrix size debug parameter
4a35ad0 Pack B matrix for sequential column reads
```

### 当前计算结构

当前 accelerator 的计算方式是：

```text
输出列并行度：2
k/lane 并行度：1
每个 MAC cycle 的乘法数：2
累加精度：INT32
NMSE：0
```

也就是说，每次计算两个输出：

```text
C[i][j] 和 C[i][j+1]
```

内部有两个累加器：

```verilog
acc_even
acc_odd
```

每个 MAC cycle 做两个 INT8 乘法和两个 INT32 累加。

### 验证环境

当前主要使用 WSL Ubuntu 22.04：

```text
Verilator 4.038
Python 3
numpy
```

工作目录：

```bash
cd /mnt/d/projects/Project8/lab8_flow_fast/lab8_flow_fast
```

正式 512x512 验证命令：

```bash
make clean
make generate_input
make verilator-build
make verilator-run
make check_result
```

验证结果：

```text
Input check: Correct!
Result file: obj_dir/result_mem.csv
>>loss is 0.0
>>relative_loss is 0.0
PASS
```

## 已完成优化 1：小尺寸参数化

为了方便调试和优化，当前 flow 支持用 `SIZE` 切换矩阵尺寸。默认仍然是正式的 `512`。

示例：

```bash
make clean
make verilator-all SIZE=32
make check_result SIZE=32
```

支持的 `SIZE`：

```text
8 到 512 之间，能够被 8 整除的偶数
例如：16 / 32 / 64 / 128 / 256 / 512
```

验证结果：

```text
SIZE=32：PASS
SIZE=512：PASS
```

这个功能的意义是：后续优化时先用小矩阵快速验证地址、byte 顺序、写回格式和状态机，再切回 512x512 做正式检查。

## 已完成优化 2：B 矩阵重排

当前已经将 B 矩阵的输入布局改成更适合 accelerator 读取的形式。

### 优化前布局

B 矩阵从地址 `0x8000` 开始，按行存放：

```text
B address = B_BASE + row * WORDS_PER_ROW + col_word
```

这种布局下，计算某一列时，访问 B 会出现跳跃。

### 优化后布局

B 仍然从地址 `0x8000` 开始，但改成按 `col_word` 分组，再按 k 方向连续存放：

```text
B address = B_BASE + col_word * MATRIX_SIZE + row
```

RTL 中对应地址为：

```verilog
B_BASE_ADDR + col_word_index * MATRIX_SIZE + (word_index * 8 + byte_lane)
```

### 优化意义

这个优化不改变最终结果，也不改变精度。它的作用是：

- 让 B 的访问更连续。
- 简化后续并行计算时的地址模式。
- 为 4 列并行、8 列并行和脉动阵列做准备。

### 验证结果

小尺寸验证：

```bash
make clean
make generate_input SIZE=32
make verilator-build SIZE=32
make verilator-run
make check_result SIZE=32
```

结果：

```text
Input check: Correct!
Result file: obj_dir/result_mem.csv
>>loss is 0.0
>>relative_loss is 0.0
PASS
```

正式尺寸验证：

```bash
make clean
make generate_input
make verilator-build
make verilator-run
make check_result
```

结果：

```text
Input check: Correct!
Result file: obj_dir/result_mem.csv
>>loss is 0.0
>>relative_loss is 0.0
PASS
```

## 后续优化主线

后续优化分为三条线：

```text
1. 普通并行化版本：作为对照和过渡
2. 脉动阵列版本：作为重点优化方向
3. sweep：最终比较不同版本的 PPA 和 score
```

## 路线 A：普通并行化对照版本

普通并行化可以先做一个较稳的版本：

```text
opt/col4-lane1
```

目标：

```text
输出列并行度：2 -> 4
k/lane 并行度：1
每周期乘法数：2 -> 4
NMSE：0
```

计算方式从一次算两个输出：

```text
C[i][j], C[i][j+1]
```

变成一次算四个输出：

```text
C[i][j], C[i][j+1], C[i][j+2], C[i][j+3]
```

对应增加四个累加器：

```verilog
acc0
acc1
acc2
acc3
```

最后写两个 result word：

```text
{C[i][j],   C[i][j+1]}
{C[i][j+2], C[i][j+3]}
```

这个版本的意义：

- 改动可控。
- 不改变精度。
- 可以作为脉动阵列之前的并行化对照版本。
- 可以帮助验证 B 重排是否适合相邻列并行读取。

当前状态：

```text
分支：opt/col4-lane1
实现状态：已实现
输出列并行度：4
k/lane 并行度：1
每周期乘法数：4
NMSE：0
```

实现要点：

- 将 `acc_even / acc_odd` 扩展为 `acc0 / acc1 / acc2 / acc3`。
- 每个 MAC cycle 同时累加 4 个相邻输出列。
- 将写回拆成 `S_WRITE0` 和 `S_WRITE1`，分别写两个 result word。
- `col_pair` 每轮前进 2，对应一次完成 4 列。

验证结果：

```text
SIZE=32：PASS
SIZE=512：PASS
```

如果这个版本通过，可以继续探索：

```text
opt/col4-lane2
opt/col4-lane4
opt/col8-lane1
opt/col8-lane2
```

## 路线 B：脉动阵列重点版本

老师课上讲过脉动阵列，因此它应该作为后续优化主线，而不是只作为附加尝试。

建议从较小的脉动阵列开始：

```text
opt/systolic-4x4
```

### 目标

```text
PE 数量：4x4 = 16
每周期最多 16 个 INT8 MAC
累加精度：INT32
NMSE：0
```

### 基本思路

一次计算一个 4x4 的 C tile：

```text
C[i + 0][j + 0..3]
C[i + 1][j + 0..3]
C[i + 2][j + 0..3]
C[i + 3][j + 0..3]
```

每个 PE 负责一个输出元素：

```text
PE[r][c] -> C[i + r][j + c]
```

对每个 k：

```text
读取 4 个 A 元素：A[i + 0][k], A[i + 1][k], A[i + 2][k], A[i + 3][k]
读取 4 个 B 元素：B[k][j + 0], B[k][j + 1], B[k][j + 2], B[k][j + 3]
16 个 PE 同时做 MAC
```

完成全部 k 后，写回 4x4 共 16 个结果，也就是 8 个 result words。

### 需要注意的问题

当前 testbench 的 input memory 是单个 64-bit 读口。如果直接做 4x4 脉动阵列，每个 k 理想情况下需要同时喂入：

```text
4 个 A 元素 + 4 个 B 元素
```

单端口 memory 可能成为瓶颈。因此第一版可以采用：

```text
先分多周期 preload A/B 数据
再让 PE 阵列做并行 MAC
```

或者后续进一步考虑：

```text
将 SRAM port 拉到 accelerator 顶层
使用更宽输入
使用多 bank 输入
内部 buffer 缓存 tile
```

课程说明中 input memory 不计入最终 PPA，这给数据供给结构留下了优化空间。但综合时需要注意：最终 PPA 应剔除 SRAM macro，只看 accelerator。

### 为什么先做 4x4

不建议一开始直接做 16x16 或 32x32，因为：

- 面积会快速增大。
- 评分中 `area^2` 惩罚很重。
- 控制和数据搬运复杂度会上升。
- 如果 memory bandwidth 跟不上，大阵列不一定带来实际时间收益。

4x4 是一个比较合理的第一版：结构清楚、报告容易解释、PPA 风险相对可控。

## 路线 C：最终 sweep

最后应该对不同版本做 sweep，找综合得分最优点。

建议比较的版本：

```text
baseline-2x1
col4-lane1
col4-lane2
col4-lane4
col8-lane1
systolic-4x4
systolic-8x4
systolic-8x8
```

最终表格建议包含：

```text
version
MAC/cycle
NMSE
cycle
clock period
time(us)
area
power
score
PASS/FAIL
```

表格模板：

| Version | MAC/cycle | NMSE | Cycle | Clock(ns) | Time(us) | Area | Power | Score | Result |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| baseline-2x1 | 2 | 0 | TODO | TODO | TODO | TODO | TODO | TODO | PASS |
| col4-lane1 | 4 | 0 | TODO | TODO | TODO | TODO | TODO | TODO | TODO |
| col4-lane2 | 8 | 0 | TODO | TODO | TODO | TODO | TODO | TODO | TODO |
| systolic-4x4 | 16 | 0 | TODO | TODO | TODO | TODO | TODO | TODO | TODO |

## 建议的分支管理

建议用 Git 分支保存不同优化路线：

```text
main
opt/col4-lane1
opt/col4-lane2
opt/systolic-4x4
opt/systolic-8x4
opt/sweep
```

创建分支示例：

```bash
git switch main
git switch -c opt/systolic-4x4
```

切换回稳定版本：

```bash
git switch main
```

这样即使某个优化分支暂时跑不通，也不会污染已经 PASS 的稳定版本。

## 后续追加模板

### Optimization N：标题

分支：

```text
TODO
```

提交：

```text
TODO
```

目标：

```text
TODO
```

设计改动：

```text
TODO
```

验证命令：

```bash
make clean
make verilator-all SIZE=32
make check_result SIZE=32

make clean
make verilator-all
make check_result
```

验证结果：

```text
TODO
```

PPA 结果：

```text
TODO
```

结论：

```text
TODO
```
