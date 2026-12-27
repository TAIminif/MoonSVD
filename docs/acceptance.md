# MoonSVD 终验自查

以下按十二月月赛的九项要求核对。验收依据为 12 月 31 日 23:59 的 GitHub 仓库快照。已通过审核的项目按通知更新仓库即可。当前 Mooncakes 发布版本为 `0.6.3`。

| 验收项 | 实现与验证证据 |
| --- | --- |
| 1. 主要语言及编译器 | 语义解析、继承和数组展开、校验、查询、比较、JSON 输出均由 MoonBit 实现。CI 检查并记录 `moonc` 版本，最低为 `1.0.0-rc3`。 |
| 2. 公开仓库与提交 | [TAIminif/MoonSVD](https://github.com/TAIminif/MoonSVD) 公开可访问，默认分支为 `main`；[提交历史](https://github.com/TAIminif/MoonSVD/commits/main/)保留功能开发和修复记录。 |
| 3. 源码与核心功能 | 根包按 XML、数值、继承、数组、模型、查询索引、位域解码、校验和比较组织；`bridge/` 提供 JS 接口，`bin/` 提供文件宿主。支持范围及限额见 [README](../README.md#支持范围)。 |
| 4. README 与复现 | README 包含目标、工具链最低版本、Git 克隆、构建、CLI 调用、Mooncakes 安装、包引用和输出说明。 |
| 5. 持续集成 | [CI 配置](../.github/workflows/ci.yml)覆盖格式、编译器版本、检查、构建、测试、运行示例、CLI、外部样本及源码打包；运行结果见 [GitHub Actions](https://github.com/TAIminif/MoonSVD/actions/workflows/ci.yml)。 |
| 6. 可运行示例 | `moon run examples/inspect` 输出 `TIMER.CTRL @ 40000004, EN=1`；`moon run examples/views` 展示同名同址的全部视图和分组选择；另有批量位域解码、文件查询、错误校验和版本差异样例。 |
| 7. 核心测试 | 80 项核心测试在 wasm-gc、wasm、js、native 四个后端通过，覆盖继承、数组、边界、别名、校验、差异、JSON、XML 声明、批量位域解码、查询索引、同名同址替代视图、数组别名及替代寄存器组。CLI 脚本独立核对退出码及六份固定哈希厂商样本。 |
| 8. Mooncakes 发布 | [guoqi/moonsvd@0.6.3](https://mooncakes.io/docs/guoqi/moonsvd@0.6.3) 已公开发布，已在独立项目中从注册表安装，并在三个后端运行公开 API。源码地址指向本 GitHub 仓库。 |
| 9. 开源许可证 | 根 [LICENSE](../LICENSE) 采用 [OSI 批准的 Apache-2.0](https://opensource.org/license/apache-2.0)。通用 XML 依赖及其传递依赖声明 Apache-2.0；原创样例随项目分发，厂商样本按来源链接和固定哈希获取，仓库不打包重分发这些样本。 |

复现命令、样本许可来源、资源限额与发布验证详见[验证说明](verification.md)。RP2350 原样本包含四处继承的复位掩码超出位宽，脚本逐项核对其预期诊断；不应将这些原文件问题视作零诊断样本。

当前声明范围为寄存器布局、位域元数据与读写行为。完整 XSD 合规性、枚举值定义、中断说明、地址块权限和厂商扩展不在本版本承诺范围内。

同名同址替代视图的规范依据、修复范围和可复现命令见[兼容说明](alternate-views.md)。
