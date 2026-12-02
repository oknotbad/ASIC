# Lab 4 Pooling 模块代码详解

> 本文档逐段讲解 `pooling.v` 的设计思路、每行代码含义、变量关系与时序行为，便于向老师答辩和自查。

---

## 一、模块整体结构

```
pooling.v 共 135 行，分三大块：
├── 接口声明        (第 6~16 行)   — 与 PPT 一致的输入输出信号
├── 内部声明        (第 21~38 行)  — 状态、计数器、存储、配置锁存
├── always 块 1     (第 43~96 行)  — 主状态机（IDLE/RECV/CALC/OUT）
└── always 块 2     (第 101~133 行)— CALC 态并行计算所有窗口
```

模块只有一个职责：**收满 4×4=16 个数据 → 算出所有窗口的池化结果 → 串行输出**。

---

## 二、接口声明（第 6~16 行）

```verilog
module pooling(
    input  wire       clk,        // 时钟
    input  wire       rst,        // 高有效复位
    input  wire       en,         // 模块使能
    input  wire       pool_mode,  // 0=最大池化, 1=平均池化
    input  wire       stride,     // 0=步长1, 1=步长2
    input  wire [7:0] data,       // 串行输入数据
    input  wire       data_vld,   // 输入有效标志
    output reg  [7:0] o_data,     // 串行输出结果
    output reg        o_data_vld  // 输出有效标志
);
```

| 信号 | 类型 | 说明 |
|------|------|------|
| `clk`/`rst` | wire | 时钟与高有效异步复位（`posedge rst` 触发） |
| `en` | wire | 模块使能，低时模块不接收数据 |
| `pool_mode`/`stride` | wire | 配置信号，在 IDLE 态采样锁存 |
| `data`/`data_vld` | wire | 串行输入握手对，`data_vld=1` 时 `data` 有效 |
| `o_data`/`o_data_vld` | reg | 串行输出握手对，`o_data_vld=1` 时 `o_data` 有效 |

**为什么 `o_data` 是 `reg`？** 因为它在 always 块里被赋值，时序逻辑输出必须是 reg 类型。`data` 是外部驱动，用 wire 即可。

---

## 三、内部声明（第 21~38 行）

### 3.1 状态定义

```verilog
localparam IDLE = 2'd0;
localparam RECV = 2'd1;
localparam CALC = 2'd2;
localparam OUT  = 2'd3;
```

用 `localparam` 而非 `parameter`：这四个状态是模块内部私有常量，不希望外部覆写，`localparam` 正好禁止被实例化时改值。

### 3.2 状态与计数器

```verilog
reg [1:0]  state;       // 当前状态(2bit 编码 4 个状态)
reg [4:0]  cnt;         // 输入计数 0~15  (4bit 不够, 用 5bit)
reg [3:0]  out_cnt;     // 输出计数 0~8   (4bit 够 0~9)
```

| 变量 | 位宽 | 为何这个位宽 |
|------|------|-------------|
| `state` | 2bit | 4 个状态刚好 2² |
| `cnt` | 5bit | 要表示 0~15，4bit 只到 15 但计数过程中会出现 15+1 的中间态，留 5bit 更安全 |
| `out_cnt` | 4bit | 最大 8（步长1 的第 9 个），4bit 到 15 足够 |

### 3.3 存储结构

```verilog
reg [7:0]  mem [0:15];    // 4x4 输入数据缓存, mem[r*4+c]
reg [7:0]  out_buf [0:8]; // 结果缓冲(最多 9 个)
```

**为什么用一维不用二维？** Verilog-2001 标准不支持二维数组，一维 `mem[r*4+c]` 是标准写法，综合友好、可移植。详见"Z 字形输入与地址映射"一节。

**`out_buf` 为什么开 9 个？** 步长1 最多输出 3×3=9 个，步长2 只用前 4 个，多开的 5 个在步长2 时不会被读，不浪费资源（综合器会优化掉）。

### 3.4 配置锁存

```verilog
reg        pm_latch;     // 锁存的 pool_mode
reg        st_latch;     // 锁存的 stride
```

**为什么要锁存？** 防止计算过程中外部改动 `pool_mode`/`stride` 导致同一批次结果不一致。在 IDLE 态采样一次，整批 CALC 使用锁存值。

### 3.5 计算中间变量

```verilog
integer i;                       // for 循环变量(窗口序号 0~8)
reg [7:0] a, b, c_e, d;          // 窗口 4 元素
reg [7:0] tmp_max, tmp_avg, tmp_res;  // 最大/平均/选择结果
integer wr, wc;                  // 窗口起点行列
```

| 变量 | 用途 |
|------|------|
| `i` | for 循环游标，遍历 9 个窗口 |
| `a/b/c_e/d` | 当前窗口的左上、右上、左下、右下 4 个像素 |
| `tmp_max` | 4 数最大值（三次比较得到） |
| `tmp_avg` | 4 数平均（求和右移 2 位） |
| `tmp_res` | 根据 `pm_latch` 选 max 或 avg |
| `wr/wc` | 窗口起点的行号、列号 |

**为什么 `c_e` 不叫 `c`？** 因为 Verilog 区分大小写但 `c` 容易和列号 `wc` 混淆，加 `_e`（element）表示是窗口元素之一。

---

## 四、主状态机（第 43~96 行）

### 4.1 敏感列表与复位

```verilog
always @(posedge clk or posedge rst) begin
    if (rst) begin
        state      <= IDLE;
        cnt        <= 5'd0;
        out_cnt    <= 4'd0;
        o_data     <= 8'd0;
        o_data_vld <= 1'b0;
    end else begin
        ...
    end
end
```

- `posedge clk or posedge rst`：**异步复位**，rst 上升沿立即生效，不等时钟。
- 复位时把状态机拉回 IDLE，所有计数器清零，输出无效。`mem` 和 `out_buf` 不清（省资源，且 IDLE 态会重新写入）。

### 4.2 IDLE 态（第 53~64 行）

```verilog
IDLE: begin
    o_data_vld <= 1'b0;        // 输出无效
    cnt        <= 5'd0;        // 计数器清零
    out_cnt    <= 4'd0;
    if (en && data_vld) begin  // 使能且数据有效
        mem[0]   <= data;      // 第1个数据直接写入 mem[0]
        cnt      <= 5'd1;      // 计数器置1(已收1个)
        pm_latch <= pool_mode; // 锁存配置
        st_latch <= stride;
        state    <= RECV;      // 转接收态
    end
end
```

**关键设计：第 1 个数据在 IDLE 态就写入 `mem[0]`**，而不是等到 RECV 态。这样：
- `cnt` 从 1 开始，RECV 态写 `mem[1]~mem[15]`，共 15 个，加上 IDLE 的 1 个 = 16 个，刚好。
- 避免了"RECV 态第一个拍要特殊处理 cnt=0"的复杂逻辑。

**为什么在这里锁存配置？** 此刻是模块"开始干活"的起点，把外部配置固化下来，后续 CALC 用锁存值，保证整批计算一致。

### 4.3 RECV 态（第 66~75 行）

```verilog
RECV: begin
    if (en && data_vld) begin      // 仅在数据有效时接收
        mem[cnt] <= data;          // 写入当前地址
        if (cnt == 5'd15) begin    // 收满16个
            state <= CALC;         // 转计算态
        end else begin
            cnt <= cnt + 1'b1;     // 否则计数器+1
        end
    end
end
```

**行为**：
- `data_vld=0` 的拍：什么都不做，`cnt` 保持，等数据。这支持"非连续输入"（数据之间可以有间隔）。
- `data_vld=1` 的拍：写入 `mem[cnt]`，`cnt` 递增。
- `cnt==15` 时写入 `mem[15]` 后**不递增**，直接转 CALC。

**时序细节**：`mem[cnt] <= data` 是非阻塞，`mem[15]` 的值在**下一个时钟沿**才真正更新。CALC 态在下一拍执行，此时 `mem[15]` 已就绪，计算正确。

### 4.4 CALC 态（第 77~81 行）

```verilog
CALC: begin
    state   <= OUT;       // 1拍后转输出态
    out_cnt <= 4'd0;      // 输出计数器归零
end
```

**CALC 态本身只做状态跳转**，真正的计算在 **always 块 2**（第 101~133 行）里，由 `state == CALC` 触发。

**为什么分两个 always 块？** Verilog 中一个 always 块里对同一变量既做状态跳转又做大批量计算会让代码臃肿；分成"控制通路"（块1）和"数据通路"（块2）更清晰，也符合硬件设计中控制/数据分离的惯例。

**时序**：
```
拍N-1 (RECV, cnt=15): 写 mem[15], state<=CALC
拍N   (CALC):         块2算完所有窗口写 out_buf, 块1 state<=OUT
拍N+1 (OUT):          开始输出 out_buf[0]
```

### 4.5 OUT 态（第 83~91 行）

```verilog
OUT: begin
    o_data      <= out_buf[out_cnt];   // 输出当前结果
    o_data_vld  <= 1'b1;               // 输出有效
    if (out_cnt == (out_num - 1)) begin
        state <= IDLE;                 // 输出完, 回IDLE
    end else begin
        out_cnt <= out_cnt + 1'b1;     // 否则下一个
    end
end
```

**行为**：
- 每拍输出一个 `out_buf[out_cnt]`，`o_data_vld` 拉高。
- `out_cnt` 从 0 递增到 `out_num-1`，到顶后回 IDLE。
- `out_num` 是步长2 时 4、步长1 时 9，在 CALC 态由 always 块 2 设置。

**时序细节**：`o_data <= out_buf[out_cnt]` 是非阻塞，所以 `o_data` 在**下一拍**才更新。即：
```
拍N+1 (OUT, out_cnt=0): o_data<=out_buf[0], o_data_vld<=1
拍N+2 (OUT, out_cnt=1): o_data<=out_buf[1], o_data_vld<=1
...
```
外部在 `o_data_vld=1` 时采样 `o_data`，拿到的是上一拍写入的 `out_buf[out_cnt-1]`——这是标准的时序输出握手，TB 的采样逻辑与此匹配。

### 4.6 default 态

```verilog
default: state <= IDLE;
```

防御性编码，防止状态机跑飞（虽然 2bit 只能表示 4 个合法状态，但加上 default 是好习惯）。

---

## 五、CALC 态并行计算（第 101~133 行）

### 5.1 触发条件

```verilog
always @(posedge clk or posedge rst) begin
    if (rst) begin
        out_num <= 4'd0;
    end else if (state == CALC) begin
        ...
    end
end
```

**只在 `state==CALC` 时执行**，其余拍保持不动。这与 always 块 1 的 CALC 态在同一时钟沿触发，两个块并行执行。

### 5.2 输出个数设定

```verilog
out_num <= (st_latch == 1'b1) ? 4'd4 : 4'd9;
```

| `st_latch` | 含义 | `out_num` |
|-----------|------|-----------|
| 1 | 步长2 | 4（2×2 输出） |
| 0 | 步长1 | 9（3×3 输出） |

### 5.3 窗口遍历（核心）

```verilog
for (i = 0; i < 9; i = i + 1) begin
    if (st_latch == 1'b1) begin
        // 步长2: 窗口起点 (0,0)(0,2)(2,0)(2,2) -> i=0,1,2,3
        wr = (i / 2) * 2;
        wc = (i % 2) * 2;
    end else begin
        // 步长1: 窗口起点 (0,0)..(2,2) -> i=0..8
        wr = i / 3;
        wc = i % 3;
    end
    ...
end
```

**步长2 的窗口起点映射**（i=0~3，只用前 4 个）：

| i | wr=(i/2)*2 | wc=(i%2)*2 | 起点(wr,wc) |
|---|-----------|-----------|------------|
| 0 | 0 | 0 | (0,0) |
| 1 | 0 | 2 | (0,2) |
| 2 | 2 | 0 | (2,0) |
| 3 | 2 | 2 | (2,2) |

**步长1 的窗口起点映射**（i=0~8，用全部 9 个）：

| i | wr=i/3 | wc=i%3 | 起点(wr,wc) |
|---|-------|-------|------------|
| 0 | 0 | 0 | (0,0) |
| 1 | 0 | 1 | (0,1) |
| 2 | 0 | 2 | (0,2) |
| 3 | 1 | 0 | (1,0) |
| ... | ... | ... | ... |
| 8 | 2 | 2 | (2,2) |

**为什么步长2 也循环 9 次？** for 循环固定 9 次，步长2 时 i=4~8 算出的结果也会写进 `out_buf[4~8]`，但 OUT 态只读 `out_buf[0~3]`（`out_num=4`），多算的 5 个被忽略。这样代码统一，不用写两套循环。

### 5.4 取窗口 4 元素

```verilog
a   = mem[wr*4 + wc];          // 左上
b   = mem[wr*4 + wc + 1];      // 右上
c_e = mem[(wr+1)*4 + wc];      // 左下
d   = mem[(wr+1)*4 + wc + 1];  // 右下
```

**地址映射**：`mem[r*4+c]` 对应第 r 行 c 列。窗口起点 `(wr,wc)` 的 2×2 区域：

```
(wr,wc)   (wr,wc+1)
(wr+1,wc) (wr+1,wc+1)
```

对应地址：
```
mem[wr*4+wc]     mem[wr*4+wc+1]
mem[(wr+1)*4+wc] mem[(wr+1)*4+wc+1]
```

**为什么用阻塞赋值 `=`？** 这些是中间变量，在同一拍内被多次引用（先算 max 再算 avg 再选），阻塞赋值保证按顺序更新，非阻塞会导致读到旧值。最终结果 `out_buf[i]` 用非阻塞 `<=`，符合时序逻辑规范。

### 5.5 最大池化

```verilog
tmp_max = (a > b) ? a : b;              // 先比 a,b
tmp_max = (tmp_max > c_e) ? tmp_max : c_e;  // 再和 c_e 比
tmp_max = (tmp_max > d) ? tmp_max : d;      // 再和 d 比
```

**三次两两比较**得到 4 数最大值。等价于 `max(a, max(b, max(c_e, d)))`。

**为什么不用函数？** Verilog 函数在综合时也是展开成组合逻辑，这里直接写更直观，且避免函数定义的额外代码。

### 5.6 平均池化

```verilog
tmp_avg = (a + b + c_e + d) >> 2;
```

**4 个 8bit 相加最大 4×255=1020，需要 10bit**，但 Verilog 会自动扩展位宽。`>>2` 右移 2 位等价于除以 4 并截断，结果回到 8bit 范围（最大 255）。

**截断 vs 四舍五入**：
- 截断 `(a+b+c_e+d) >> 2`：直接丢小数，纯移位，0 资源
- 四舍五入 `(a+b+c_e+d + 2) >> 2`：多一个加法器

本设计选截断，资源更省，符合 ASIC 简化原则。

### 5.7 模式选择与写入

```verilog
tmp_res = (pm_latch == 1'b0) ? tmp_max : tmp_avg;
out_buf[i] <= tmp_res;
```

- `pm_latch=0`（最大池化）→ 存 `tmp_max`
- `pm_latch=1`（平均池化）→ 存 `tmp_avg`
- `out_buf[i] <= tmp_res` 用非阻塞，9 个窗口的结果在**同一拍末尾**一起更新。

---

## 六、Z 字形输入与地址映射

### 6.1 输入顺序

PPT 要求"池化数据图以 Z 形串行进入"，即**行优先**：

```
输入序号:  0  1  2  3    4  5  6  7    8  9 10 11   12 13 14 15
对应位置: (0,0)(0,1)(0,2)(0,3)(1,0)(1,1)(1,2)(1,3)(2,0)(2,1)(2,2)(2,3)(3,0)(3,1)(3,2)(3,3)
写入地址:  mem[0] mem[1] ... mem[15]
```

### 6.2 地址公式

```
第 n 个输入 → mem[n]
mem[r*4+c] = 第 r 行 c 列的元素
```

**Z 字形 = 行优先 = 直接按序号写入一维数组**，无需任何坐标变换，这是用一维数组的一大优势。

### 6.3 窗口到地址的映射示例

以窗口起点 `(1,1)` 为例：

```
窗口:  (1,1) (1,2)
       (2,1) (2,2)

地址:  mem[1*4+1]=mem[5]   mem[1*4+2]=mem[6]
       mem[2*4+1]=mem[9]   mem[2*4+2]=mem[10]
```

即取 `mem[5], mem[6], mem[9], mem[10]` 四个元素。

---

## 七、完整时序示例

以**用例1（最大池化，步长2）**为例，输入图：

```
1  3  2  4
5  6  7  8
9 10 11 12
13 14 15 16
```

### 7.1 时序表

| 拍 | state | cnt | data | data_vld | 动作 | o_data | o_data_vld |
|----|-------|-----|------|----------|------|--------|------------|
| 0 | IDLE | 0 | 1 | 1 | 写 mem[0]=1, cnt=1, 锁存配置, →RECV | 0 | 0 |
| 1 | RECV | 1 | 3 | 1 | 写 mem[1]=3, cnt=2 | 0 | 0 |
| 2 | RECV | 2 | 2 | 1 | 写 mem[2]=2, cnt=3 | 0 | 0 |
| ... | ... | ... | ... | ... | ... | 0 | 0 |
| 15 | RECV | 15 | 16 | 1 | 写 mem[15]=16, →CALC | 0 | 0 |
| 16 | CALC | 15 | - | 0 | 块2算完4个窗口, out_num=4, →OUT | 0 | 0 |
| 17 | OUT | 0 | - | 0 | o_data=out_buf[0]=6 | 6 | 1 |
| 18 | OUT | 1 | - | 0 | o_data=out_buf[1]=8 | 8 | 1 |
| 19 | OUT | 2 | - | 0 | o_data=out_buf[2]=14 | 14 | 1 |
| 20 | OUT | 3 | - | 0 | o_data=out_buf[3]=16, →IDLE | 16 | 1 |
| 21 | IDLE | 0 | - | 0 | 等待下一轮 | 0 | 0 |

### 7.2 CALC 拍内部发生了什么

在拍 16（state=CALC）的时钟上升沿，always 块 2 执行：

```
out_num <= 4  (步长2)

i=0: wr=0, wc=0 → a=mem[0]=1, b=mem[1]=3, c_e=mem[4]=5, d=mem[5]=6
     tmp_max = max(1,3,5,6) = 6
     tmp_avg = (1+3+5+6)>>2 = 3
     out_buf[0] <= 6  (pm_latch=0 选 max)

i=1: wr=0, wc=2 → a=mem[2]=2, b=mem[3]=4, c_e=mem[6]=7, d=mem[7]=8
     tmp_max = max(2,4,7,8) = 8
     out_buf[1] <= 8

i=2: wr=2, wc=0 → a=mem[8]=9, b=mem[9]=10, c_e=mem[12]=13, d=mem[13]=14
     tmp_max = max(9,10,13,14) = 14
     out_buf[2] <= 14

i=3: wr=2, wc=2 → a=mem[10]=11, b=mem[11]=12, c_e=mem[14]=15, d=mem[15]=16
     tmp_max = max(11,12,15,16) = 16
     out_buf[3] <= 16

(i=4~8 也算了，但 OUT 态不读)
```

所有 `out_buf[i] <= tmp_res` 在**同一拍末尾**生效，拍 17 进入 OUT 态时 `out_buf` 已就绪。

---

## 八、变量关系总览

```
外部输入                     锁存                    存储
───────                    ─────                  ─────
pool_mode ──IDLE采样──► pm_latch ──CALC用──► tmp_res 选择
stride    ──IDLE采样──► st_latch ──CALC用──► out_num, wr/wc 映射
data      ──IDLE/RECV──► mem[cnt] ──CALC读──► a,b,c_e,d ──算──► out_buf[i]
data_vld  ──握手控制──► cnt 递增

内部计数                              输出
────────                            ─────
cnt:     IDLE=1 → RECV 递增到15      out_cnt: CALC=0 → OUT 递增到 out_num-1
state:   IDLE→RECV→CALC→OUT→IDLE     o_data = out_buf[out_cnt]
                                     o_data_vld = (state==OUT)
```

---

## 九、设计取舍说明

| 决策 | 选择 | 理由 |
|------|------|------|
| 一维 vs 二维数组 | 一维 `mem[0:15]` | Verilog-2001 标准，综合友好 |
| 异步 vs 同步复位 | 异步（`posedge rst`） | ASIC 常见，复位不依赖时钟 |
| CALC 单拍 vs 多拍流水 | 单拍并行 | PPT 要求"自主开始计算"，单拍最简单；9 窗口并行逻辑深度可控 |
| 平均池化精度 | 截断 `>>2` | 纯移位 0 资源，ASIC 简化原则 |
| for 循环固定 9 次 | 步长2 时多算 5 个 | 代码统一，综合器优化掉无用逻辑 |
| 配置锁存 | IDLE 采样 | 防计算中途配置变化导致结果不一致 |
| 两个 always 块 | 控制/数据分离 | 代码清晰，符合硬件设计惯例 |

---

## 十、常见疑问解答

### Q1: 为什么 IDLE 态就写了 mem[0]，不在 RECV 态统一写？
如果 RECV 态从 cnt=0 开始写，需要额外逻辑判断"第一个数据"，且 cnt=0 时写入后要跳到 cnt=1，与后续递增逻辑不统一。在 IDLE 态直接写 mem[0] 并把 cnt 置 1，RECV 态从 cnt=1 开始干净递增，逻辑更简单。

### Q2: CALC 态只有 1 拍，组合逻辑会不会太长？
9 个窗口并行计算，每个窗口是 3 次比较 + 1 次加法 + 1 次移位 + 1 个 mux，组合逻辑深度约 6~8 级。Artix-7 下 100MHz 时序充裕。若需更高频率可改流水线逐窗口算。

### Q3: 步长2 时 out_buf[4~8] 被多算了，浪费吗？
综合器会分析 out_buf[4~8] 在步长2 时不会被 OUT 态读取（out_num=4），将其优化为无关项，不浪费实际硬件。

### Q4: 如果计算过程中 rst 拉高怎么办？
异步复位立即生效，state 回 IDLE，out_buf 内容作废。下一轮重新收数据重算，结果正确。

### Q5: data_vld 不是每拍都拉高会怎样？
RECV 态只在 `data_vld=1` 时写 mem 和递增 cnt，`data_vld=0` 的拍保持等待。支持非连续输入，模块不丢数据。

---

*本文档配合 `pooling.v` 源码阅读，逐行讲解完毕。*