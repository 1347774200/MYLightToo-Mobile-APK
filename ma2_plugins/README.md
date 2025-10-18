# Quick Preset Creator (grandMA2 插件)

Quick Preset Creator 是一个 grandMA2 控台 Lua 插件，可以根据当前选中的灯具，自动识别可用属性并批量创建对应类型的 Preset 素材。插件内置友好的图形界面，可一次性完成多种属性的 Preset 初始化，大幅节省灯光师在建库阶段的重复操作时间。

![QuickPresetCreator 工作流概览](https://user-images.githubusercontent.com/placeholder/quick-preset-creator.png)

## 功能亮点

- **灯具属性智能识别**：自动分析当前选择中所有灯具的灯库，支持 Color、Gobo、Beam、Dimmer、Position、Focus、Shutter 等常见属性类别。
- **批量创建 Preset**：可配置每种属性需要生成的 Preset 数量、命名前缀和 Pool 起始编号，避免手动重复操作。
- **安全防重**：在默认配置下不会覆盖已存在的 Preset，实现智能跳过并在日志中给出提示。
- **友好的 UI**：提供图形化对话框，勾选所需属性、配置参数即可一键生成 Preset；在高级 UI 不可用时自动退化为简易输入模式。
- **灵活配置**：通过 `config.lua` 自定义默认前缀、关键字匹配规则、自动填充选项等。

## 文件结构

```
ma2_plugins/
├── QuickPresetCreator.lua      # 主插件脚本
├── config.lua                  # 默认配置
├── README.md                   # 使用说明与文档
└── examples/
    └── test_fixtures.txt       # 示例灯具属性关键字
```

## 安装步骤

1. 将 `ma2_plugins` 文件夹复制到 grandMA2 控台或 onPC 的插件目录（通常位于 `\gma2\plugins`）。
2. 在控台上打开 *Plugin Pool*，选择空位 `Import` -> 找到 `QuickPresetCreator.lua` 插件并导入。
3. 通过 Plugin Pool 执行插件，或为其创建快捷按钮/宏调用。

> **提示**：初次使用建议在离线环境／会话备份中测试，以免覆盖现有 Show 数据。

## 使用方法

1. 在控台中选中需要创建 Preset 的灯具，支持多类型混选。
2. 执行插件，弹出 "Quick Preset Creator" 对话框。
3. 在属性列表中勾选需要生成 Preset 的类别，设置数量、命名前缀和 Pool 起始编号。
4. 点击 **执行** 开始自动化创建，完成后可通过系统日志查看详细结果。

若控台当前不支持高级图形对话框，插件会自动切换为逐步文本输入模式，确保在不同固件版本上都能正常运行。

## 配置说明 (`config.lua`)

`config.lua` 提供以下主要配置项：

- `attribute_catalogue`：定义支持的属性类别、默认 Preset 数量、命名前缀、Preset Pool 编号及关键词匹配规则。
- `name_format`：Preset 命名格式（默认 `"%s_%02d"`）。
- `default_preset_count` / `min_preset_count` / `max_preset_count`：控制默认和允许的 Preset 数量范围。
- `default_pool_start_index`：默认的 Pool 起始编号。
- `auto_fill_defaults`：是否在创建 Preset 时自动存储当前值 (`/Values`)。
- `allow_overwrite`：设为 `true` 时允许覆盖已存在的 Preset（谨慎使用）。

根据演出项目的命名规范和 Preset 策略，均可灵活调整上述参数。

## 错误处理

- 当未选中灯具、灯库缺失属性或执行命令失败时，插件会通过对话框和 grandMA2 系统日志反馈信息。
- 如果 Preset 目标位置已存在数据且 `allow_overwrite = false`，插件会自动跳过该位置，并在完成后汇总提示。

## 测试建议

- **单一灯具类型**：例如只选 LED Par 灯具，验证 Color / Dimmer Preset 是否按预期生成。
- **混合灯具类型**：同时选中摇头灯、LED Wash 等，确认不同属性类别均被识别。
- **边界场景**：空选择或灯具无可识别属性，确认插件能给出友好提示并安全退出。

`ma2_plugins/examples/test_fixtures.txt` 提供了示例灯具属性关键字，方便离线联调或扩展关键字匹配。

## 版本与维护

- 当前版本：`v1.0.0`
- 更新日志会随后续迭代补充。
- 欢迎根据项目需求修改 `config.lua` 或扩展属性关键字，如需二次开发请在代码内补充必要注释以便维护。

如对插件有改进建议或遇到问题，欢迎在团队内部提交 Issue 或联系灯光系统支持小组。
