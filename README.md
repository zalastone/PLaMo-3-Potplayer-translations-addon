# PotPlayer OpenAI-Compatible Subtitle Translator

## 快速开始
- 将项目中的文档粘贴在Pure Codec\x64\Extension\Subtitle\Translate（这里是完美者解码的位置，Potplayer请寻找对应的位置）。
- 使用文本文档编辑脚本开头的“核心用户配置区”，填写你的 OpenAI 兼容接口地址 `CFG_API_URL`，其他字段按需调整。
- 在Potplayer右键-字幕-实时字幕翻译中选择该项目进行翻译，并更改为总是使用或是仅用于所选语言。
- 建议在Potplayer设置模型名字与APIKEY（APIKEY无则可以留空）。

## 功能概览
- 实时翻译字幕，支持任意 OpenAI 兼容接口（如 vLLM、SGLang）。
- 强化了few-shot 上下文记忆，可在配置区开关或调节长度限制。
- 可选温度覆盖，留空即使用模型默认设置。一般建议根据模型本身的建议设置使用。
- 配置理论上无要求，作者测试时是使用2张RTX5060Ti 16GB，使用vLLM+hunyuan-mt-7b BF16进行测试的，只要PD够快体验无感。

## 自定义提示
- 如需自定义提示词或输出规则，可在 `Translate` 函数内调整 system prompt。一般不建议动，有动手能力可以自己设置。

