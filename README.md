# ollama_build

Windows 上的自包含 Ollama 构建树。每个版本一个分支，仓库里自带源码、
vendored 依赖与构建脚本，不联网。

| 分支 | 内容 | 基线 | 说明 |
|---|---|---|---|
| [`v0`](v0/README.md) | `v0/` 目录树 | 上游 `ollama v0.40.21`（`e0e7301`）+ 2 个提交 | 稳定版 |
| [`v9`](v9/README.md) | `v9/` 目录树 | 上游 `ollama v0.40.21`（`e0e7301`）+ 6 个提交 | MLX 张量并行（TP）版 |

`master` 只做汇总：两个版本的源码分别放在 `v0/` 与 `v9/` 子目录下，
内容由 `v0` / `v9` 分支的最新结果合并而来。版本内的完整说明见各自的
[`README.md`](v0/README.md) 与 [`README.md`](v9/README.md)。

## 相对上游原版增加的特性

### v0 —— qwen3.5 think block 历史回放

| 特性 | 位置 | 说明 |
|---|---|---|
| 保留 assistant think block | `v0/ollama/model/renderers/renderer.go` | 给 `Qwen35Renderer` 打开 `alwaysRenderAssistantThinkBlock`，回放历史时不再丢掉 think 段 |
| prompt cache 公共前缀不再分叉 | 同上 | 回放 prompt 与 KV cache 的 token 在首个 assistant 轮次处对齐，runner 不再退化成全量 prefill |
| 回归测试 | `v0/ollama/model/renderers/qwen35_test.go` | `TestQwen35RendererReplaysAssistantThinkBlock` |
| 离线依赖转发白名单 | `v0/ollama/cmake/local.cmake` | 嵌套 MLX 构建转发 10 个 `FETCHCONTENT_SOURCE_DIR_*` / `MLX_USE_CCACHE` |

上游的对应修复 `215629609` 无法直接 `git apply`（上下文不匹配），此处是手工移植。

### v9 —— MLX 张量并行（TP）

| 特性 | 位置 | 说明 |
|---|---|---|
| TP 模型实现 | `v9/ollama/mlxrunner/model/qwen3_5/tensor_parallel.go` | 按 TP 秩切分权重，构造 sharded linear 层 |
| TP 单元测试 | `v9/ollama/mlxrunner/model/qwen3_5/tensor_parallel_test.go` | 覆盖切分与聚合逻辑 |
| 分布式运行时 | `v9/ollama/mlxrunner/nn/distributed.go` | 集合通信原语（all-reduce / all-gather）封装 |
| NCCL 通信层 | `v9/ollama/mlx/distributed.go` | Go 侧 NCCL 绑定与张量同步 |
| CUDA 同步支持 | `v9/ollama/mlx/cuda.go` | 流同步与显存管理 |
| TP / 分布式探针 | `v9/ollama/mlxrunner/tpprobe/main.go`、`distributedprobe/main.go` | 独立工具，验证 TP 链路与 NCCL 集合通信是否连通 |
| MLX 侧 NCCL 后端 | `v9/mlx`（分支 `lucloner/mlx-v0.32.5-windows-nccl`） | `mlx/distributed/nccl/nccl.cpp` 通信实现 + Windows 链接配置 |
| 架构级回退 | `v9/ollama/llm/llama_server.go` | llama.cpp 无法分片的架构（MoE 专家路由等）自动退回 layer split |
| 状态上报 | `v9/ollama/llm/status.go` | 向 API 暴露实际使用的切分模式 |
| llama.cpp 兼容补丁 | `v9/ollama/llama/compat/002-local-features.patch` | 移植到 0.40.21 的本地增强 |
| 离线依赖转发 + CUDA 工具链转发 | `v9/ollama/cmake/local.cmake` | 嵌套 MLX 构建转发 `FETCHCONTENT_SOURCE_DIR_*`、`CUDAToolkit_ROOT`，并钉死 `CMAKE_CUDA_COMPILER` |

### v9 —— llama.cpp 侧本地增强

| 特性 | 提交 | 说明 |
|---|---|---|
| NVLink peer-copy 统计 | `c5323d828`（`v9/llama.cpp`） | 打印 NVLink 点对点拷贝统计，便于诊断 TP 跨卡带宽 |
| CTRL_CLOSE_EVENT 优雅退出 | 同上 | 控制台关闭窗口时正确清理，避免残留进程锁住 DLL |

## 怎么跑

```powershell
D:\src\ollama_build\v9\build_ollama_v9.bat
D:\src\ollama_build\v0\build_ollama_v0.bat
```

- 不需要管理员权限
- 耗时 30-60 分钟，别关窗口
- 日志：`D:\src\ollama_build\v{0,9}\logs\`
- 部署：`D:\src\ollama_build\v{0,9}\out`

## 目录结构

```
D:\src\ollama_build\
├── v0\      v0 分支的版本树（源码 + vendored 依赖 + 构建脚本）
├── v9\      v9 分支的版本树（源码 + vendored 依赖 + 构建脚本）
├── .gitattributes\   *.bat 固定 CRLF，补丁固定 LF
├── .gitignore\       构建树与产物不入库
└── .gitmodules\      子模块按 v0/ v9/ 前缀声明
```
