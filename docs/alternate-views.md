# 同名同址替代视图兼容说明

## 规范依据与修复范围

[Open-CMSIS-SVD 寄存器规范](https://open-cmsis-pack.github.io/svd-spec/main/elem_registers.html)允许寄存器通过不同的 `alternateGroup` 分组共用名称与地址。`alternateRegister` 则用于具有独立名称的替代寄存器。

0.5.0 的声明表和展开名称检查只使用路径，因此把不同分组的同名寄存器误判为重复定义。0.6.0 对声明、继承、展开、查询索引、别名校验和比较统一保留视图身份。`Register.path` 与 `Register.name` 保持原始名称，`alternate_group` 区分视图，JSON 使用 `alternateGroup`。

将本页的原创样例交给已发布的 0.5.0 CLI，实际返回退出码 2，诊断为 `line 25, column 9: duplicate definition 'UART.DATA'`。新版对同一文件的 `check` 返回 0，按地址查询保留两个视图。

- `Device::at`、`RegisterIndex::at` 返回同一起始地址的全部视图。
- `find_all(path)` 返回同名称的全部视图；`find_view(path, Some(group))` 选择分组，`None` 选择无分组视图。
- `find(path)` 保留首项返回行为；CLI `lookup`、`decode` 遇到多个视图会要求 `--group`，避免静默选择。
- 派生外设及寄存器组只替换同名称、同分组的子声明。寄存器继承的分组也参与身份判断。同一作用域内同名同组、重复字段和展开后的同组名称碰撞仍报错。
- `derivedFrom` 在多个候选间不能唯一确定时明确报错；自身分组内的字段引用保留所属视图，显式分组可消歧跨作用域寄存器引用。
- 比较任一侧存在多视图时，以路径及分组匹配；重排不产生差异，单个视图的修改或删除不影响其他视图。两侧各仅有一个同名寄存器时，继续按路径比较，包括分组属性变化。
- 同名同址且分组不同属于有意的替代布局，包括不同位宽。非替代寄存器的重叠、别名悬空或循环仍会诊断。视图键和引用消歧受资源预算限制。

## 最小复现

原创文件 [alternate-views.svd](../fixtures/alternate-views.svd) 的两个 `UART.DATA` 都在 `0x40000000`。`DATA_MODE.VALUE` 占低 8 位，`CONTROL_MODE.VALUE` 占第 8 至 11 位。

```sh
moon update
moon build --target js --release
node bin/moonsvd.mjs check fixtures/alternate-views.svd
node bin/moonsvd.mjs at fixtures/alternate-views.svd 0x40000000
node bin/moonsvd.mjs lookup fixtures/alternate-views.svd UART.DATA --group CONTROL_MODE
node bin/moonsvd.mjs decode fixtures/alternate-views.svd UART.DATA 0xa05 --group CONTROL_MODE
moon run examples/views
```

`check` 返回 0，报告两个寄存器、零诊断。`at` 返回两个路径均为 `UART.DATA` 的记录，分组分别为 `DATA_MODE`、`CONTROL_MODE`，字段布局各自保留。`lookup` 仅返回选择的视图，`decode` 输出 `VALUE=0xa`。示例输出：

```text
UART.DATA [DATA_MODE]
UART.DATA [CONTROL_MODE]
CONTROL_MODE.VALUE=10
```

不指定分组的 `lookup` 或 `decode` 返回退出码 1 和歧义提示；`--group ""` 选择无分组视图，在本样例中因不存在该视图而返回未找到。此处选择寄存器描述，不会连接或读取硬件。

## 回归与独立验证

```sh
moon test --target wasm-gc --deny-warn
moon test --target wasm --deny-warn
moon test --target js --deny-warn
moon test --target native --deny-warn
python scripts/verify_cli.py --official
```

0.6.0 增加 20 项同名视图回归。CLI 验证使用独立 XML 解析计算两组字段预期值，核对完整视图集合、分组选择、解码、重排和逐视图差异，另保留六份固定哈希厂商样本回归。

样例另经官方 XSD 1.3.13 校验。固定来源为 [svd-spec b453593 的 CMSIS-SVD.xsd](https://github.com/Open-CMSIS-Pack/svd-spec/blob/b4535932500f3113d57bd2d9d245c950d3a45073/schema/CMSIS-SVD.xsd)，SHA-256 为 `67f2c16a756d5d3b75a9579d75052655c46a10486261837db51b7f0b1276a723`。样例 SHA-256 为 `819dbdd9e492af6db9605928d5af6f43782677c1ea0e3a1297d99c1f31f99c76`（LF 文本字节）。可在安装 `lxml==6.1.1` 后，下载上述固定版本的 XSD，在仓库根目录执行：

```python
from pathlib import Path
from hashlib import sha256
from lxml import etree

schema = Path("CMSIS-SVD.xsd").read_bytes()
assert sha256(schema).hexdigest() == "67f2c16a756d5d3b75a9579d75052655c46a10486261837db51b7f0b1276a723"
etree.XMLSchema(etree.fromstring(schema)).assertValid(
    etree.parse("fixtures/alternate-views.svd")
)
```

XSD 校验用于独立确认回归样例合法；MoonSVD 的实现范围仍以 README 为准。

## 替代寄存器组与地址诊断

0.6.1 识别同一父级下起始地址相同的 `alternateCluster` 关系。只有不同替代组分支之间的重叠会被视为有意共享。未找到目标、目标地址不同或引用成环时，`check` 返回 1 并报告 `alternate-cluster`。替代组内及与无关寄存器之间的重叠仍会报告。

```sh
node bin/moonsvd.mjs check fixtures/alternate-clusters.svd
node bin/moonsvd.mjs at fixtures/alternate-clusters.svd 0x40000000
```

[样例](../fixtures/alternate-clusters.svd)包含一个 32 位视图和两个相邻的 16 位寄存器。用同一份官方 XSD 校验通过，0.6.0 的 `check` 报两处重叠，0.6.1 报零诊断。按确切起始地址 `0x40000000` 查询得到 `UART.WIDE.DATA` 和 `UART.SPLIT.LOW`，在 `0x40000002` 得到 `UART.SPLIT.HIGH`。

如果同一个完整路径的替代视图分布在不同地址，`check` 报告 `alternate-group-address` 并返回 1。诊断优先以无分组视图作为参考，否则用声明列表的第一项。解析、按地址查询和按分组选择仍使用各视图的实际地址。六项新增核心测试和 CLI 回归覆盖上述结果，包括数组、嵌套、继承与无效引用。
