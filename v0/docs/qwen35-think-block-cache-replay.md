# qwen3.5 think block 缓存回放 Bug 分析与修复

> 上游分支：`fix/qwen35-think-block-cache-replay`（`lucloner/ollama` 仓库）
> 提交：`215629609 model/renderers: always render the qwen3.5 assistant think block on history replay`
> 适用构建：`D:\src\ollama_build\v0`（ollama `v0.40.21-1-g7e528ab`）

## 结论

**Bug 存在**，v0 与 v9 的代码基线都带此问题。修复方式：给 `Qwen35Renderer` 打开
`alwaysRenderAssistantThinkBlock`，使历史 assistant 轮次回放时也渲染 think block。

修复后需要**重新编译**才能生效（Go 源码改动不影响已有的 `ollama.exe`）。

## Bug 是什么

qwen3.5 的**生成轮**（generation turn）prefill 末尾总是带一个 think block：

- thinking 请求 → 渲染出完整的 `<think>...</think>`
- no-think 请求 → 通过 `emitEmptyThinkOnNoThink` 渲染一个**空**的 `<think>\n\n</think>`

但上游 qwen3.5 的 chat template 在**回放已完成的 assistant 轮次**时会把 think block
剥掉，renderer 原样镜像了这个行为。结果是：

> 回放出来的 prompt，与 KV cache 里实际持有的 token 在第一个 assistant 轮次处**分叉**。

分叉直接破坏 prompt cache 的公共前缀匹配，runner 只能在每次后续请求时退化成
**全量 prompt 重新处理**（full prefill）。

上游提交声称的实测收益：长上下文 qwen3.5 MoE 模型上，多轮 cache 复用率
从 0% 提升到 95-100%，~200k token 会话的 follow-up TTFT 从 ~76s 降到 ~2.5s。

## 为什么会分叉

判定逻辑在 `ollama/model/renderers/qwen35.go:299`：

```go
renderAssistantThinkBlock := r.alwaysRenderAssistantThinkBlock || (isThinking && i > lastQueryIndex)
```

其中 `i > lastQueryIndex` 表示"这轮在最后一个用户提问之后" —— 也就是**当前生成轮**。
历史 assistant 轮次（`i <= lastQueryIndex`）只能靠 `alwaysRenderAssistantThinkBlock`
才会渲染 think block。

修复前 `renderer.go` 的构造：

```go
case "qwen3.5", "tev1":
    renderer := &Qwen35Renderer{isThinking: true, emitEmptyThinkOnNoThink: true, useImgTags: RenderImgTags}
```

`alwaysRenderAssistantThinkBlock` 是零值 `false` ⇒ 历史轮次不渲染 think block ⇒ 分叉。

字段本身在 `Qwen35Renderer` 上早就存在（`qwen35.go:57`），qwen3.8 的构造器
（`newQwen38Renderer`，`qwen35.go:66`）与 ornith renderer（`ornith.go:11`）都把它打开了，
**只有 qwen3.5 漏了**。

## 修复

`ollama/model/renderers/renderer.go`：

```go
case "qwen3.5", "tev1":
    // The qwen3.5 assistant prefill always contains a think block: ...
    renderer := &Qwen35Renderer{isThinking: true, alwaysRenderAssistantThinkBlock: true, emitEmptyThinkOnNoThink: true, useImgTags: RenderImgTags}
    return renderer
```

### 与上游 fix 分支的差异

上游补丁**不能直接 apply 到 v0**（`git apply --check` 报 `patch does not apply`）：

| | 上游 fix 分支（v9 基线） | v0 |
|---|---|---|
| case 写法 | `case "qwen3.5":` | `case "qwen3.5", "tev1":` |

上下文不匹配，所以改动是**手工移植**的，逻辑与上游一致。

⚠️ **v0 特有影响**：`tev1` 与 `qwen3.5` 共用同一个 `Qwen35Renderer`，因此该修复
**同时改变了 tev1 的行为**。上游 fix 分支只改 qwen3.5。若 tev1 的模板语义应当与
qwen3.5 不同，需要把两者拆成独立的 renderer —— 当前按"与 qwen3.5 一致"处理。

## 验证证据

### 1. 复现（打补丁前）

用 v0 实际的 `rendererForName("qwen3.5")`，对比单轮渲染与多轮回放渲染：

```
THINK  single-turn prefix preserved by multi-turn replay: false
THINK  first divergence at byte 62
THINK  generation  ..."is 2+2?<|im_end|>\n<|im_start|>assistant\n<think>\n"
THINK  replay      ..."is 2+2?<|im_end|>\n<|im_start|>assistant\n4<|im_end|>\n<|im_start|>user\nAnd 3+3?<|im_end|>\n<|im_start|>assistant\n<think>\n"

NOTHINK single-turn prefix preserved by multi-turn replay: false
```

即：生成轮 prefill 是 `<|im_start|>assistant\n<think>\n`，历史回放却是
`<|im_start|>assistant\n4<|im_end|>` —— think block 消失。

no-think 场景同样 `false`，历史回放丢失了空的 `<think>\n\n</think>`。

### 2. 修复后

同一复现程序，两个场景都变成 `true`：

```
THINK  single-turn prefix preserved by multi-turn replay: true
NOTHINK single-turn prefix preserved by multi-turn replay: true
```

历史回放现在正确产出：

```
<|im_start|>assistant
<think>
Simple addition.
</think>

4<|im_end|>
```

### 3. 回归测试

新增 `ollama/model/renderers/qwen35_test.go:93` 的
`TestQwen35RendererReplaysAssistantThinkBlock`（内容与上游 fix 提交一致），
断言多轮回放渲染必须以单轮渲染为前缀，thinking 与 no-think 各测一次。

```
--- PASS: TestQwen35RendererUsesXMLToolCallingFormat
--- PASS: TestQwen35RendererNoThinkPrefill
--- PASS: TestQwen35RendererReplaysAssistantThinkBlock
--- PASS: TestQwen35RendererBackToBackToolCallsAndResponses
--- PASS: TestQwen35RendererInterleavedThinkingAndTools
--- PASS: TestQwen35RendererAssistantPrefillWithThinking
```

### 4. 全量套件的既有失败（非本次引入）

`go test ./model/renderers/` 有 4 个 FAIL，用 `git stash` 掉补丁后**同样失败**，
是仓库既有状态，与 qwen3.5 无关：

- `TestLFM3PublisherTemplateFixtures`
- `TestMiMoRendererReference`
- `TestQwen4PublisherTemplate`
- `TestRipplePublisherTemplate`

全是模板 fixture 的 SHA256 不匹配。

## 未验证的部分

- **cache 命中率与 TTFT 指标未实测**。上游提交声称"复用率 0% → 95-100%"、
  "TTFT ~76s → ~2.5s"，本次只验证了**渲染层前缀一致性**（bug 的直接成因），
  没有跑多轮长上下文会话去测这两个指标。
- **MLX(CUDA) 后端未做端到端推理**。MLX 是独立 runner 库，默认 discovery 不会选中它
  （`OLLAMA_LLM_LIBRARY=mlx_cuda_v13` 仍会回落到 CUDA 后端，见
  `ollama/discover/runner.go:100`）。
- **v9 未应用此修复**。v9 检出的 `lucloner/v0.40.21/v0` 分支同样缺
  `alwaysRenderAssistantThinkBlock`，其已编译产物也带此 bug。

## 相关位置速查

| 位置 | 作用 |
|---|---|
| `ollama/model/renderers/qwen35.go:57` | `alwaysRenderAssistantThinkBlock` 字段声明 |
| `ollama/model/renderers/qwen35.go:66` | qwen3.8 构造器（已打开该字段） |
| `ollama/model/renderers/qwen35.go:299` | 分叉判定逻辑 |
| `ollama/model/renderers/renderer.go:75` | **修复点** —— qwen3.5 / tev1 构造 |
| `ollama/model/renderers/ornith.go:11` | 另一个已打开该字段的 renderer |
| `ollama/model/renderers/qwen35_test.go:93` | 回归测试 |

## 复现与验证命令

```powershell
cd D:\src\ollama_build\v0\ollama

# 跑 qwen3.5 renderer 相关测试
go test ./model/renderers/ -run TestQwen35Renderer -v

# 全量 renderers 套件（注意 4 个既有 fixture 失败）
go test ./model/renderers/
```

> `go vet` 对单文件会报 `undefined: Qwen35Renderer` 之类的假错 —— 那是 `go vet`
> 只编译单文件造成的，**不是真错误**。用 `go test`（会带上整个包）为准。
