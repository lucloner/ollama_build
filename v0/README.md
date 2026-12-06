# Ollama v0 构建（自包含）

## 特点

**完全自包含**：所有源码、依赖、构建产物都在 `D:\src\ollama_build\v0` 内。
除已安装的工具链外，不读取任何 `D:\src` 之外的源码。

## 相对上游原版增加的特性

本分支 `lucloner/v0.40.21/v0` 基于上游 `ollama v0.40.21`（`e0e730131`），
比上游多 **2 个提交、3 个文件、+82 行 / -1 行**：

```
cd8d1a5ef model/renderers: always render the qwen3.5 assistant think block on history replay
7e528abaa cmake:
```

| 特性 | 位置 | 说明 |
|---|---|---|
| **qwen3.5 历史回放保留 think block** | `model/renderers/renderer.go` | 给 `Qwen35Renderer` 打开 `alwaysRenderAssistantThinkBlock`，同时作用于 `qwen3.5` 与 `tev1`（两者共用同一 renderer） |
| **prompt cache 公共前缀不再分叉** | 同上 | 修复后回放 prompt 与 KV cache 中的 token 在首个 assistant 轮次处对齐，runner 不再每次退化成全量 prefill |
| **回归测试** | `model/renderers/qwen35_test.go` | `TestQwen35RendererReplaysAssistantThinkBlock` 覆盖上述行为 |
| **离线依赖转发白名单** | `cmake/local.cmake` | 嵌套 MLX 构建转发 10 个 `FETCHCONTENT_SOURCE_DIR_*` / `MLX_USE_CCACHE`，使 MLX 的依赖全部走本地 vendored 副本，不联网 |

> 注：上游的对应修复提交 `215629609` **不能直接 `git apply` 到本分支** —— 本分支的
> case 是 `case "qwen3.5", "tev1":`，上游是 `case "qwen3.5":`，上下文不匹配。
> 此处是**手工移植**，并保留了 v0 特有的 `tev1` 合并语义。

完整分析见 [`docs\qwen35-think-block-cache-replay.md`](docs/qwen35-think-block-cache-replay.md)。

## 怎么跑

```powershell
D:\src\ollama_build\v0\build_ollama_v0.bat
```

- 不需要管理员权限
- 耗时 30-60 分钟，别关窗口
- 日志：`D:\src\ollama_build\v0\logs\`
- 部署：`D:\Model\ollama_opt_v0`

## 目录结构

```
D:\src\ollama_build\v0\
├── build_ollama_v0.bat         主构建脚本
├── build_openblas_local.bat    从源码编译 OpenBLAS（产物落在本目录）
├── ollama\                     ollama 源码（v0.40.21，已打 local.cmake 补丁）
├── llama.cpp\                  1c0ffc1a（ollama 锁定 `b12973`）
├── mlx\                        6a4891e5b
├── mlx-c\                      6127cbab（mlx-c carry 补丁）
├── cutlas\                     c58b0c81（分支 lucloner/TU102）
├── openblas\                   OpenBLAS 0.3.33 源码
├── openblas-build\             OpenBLAS CMake 构建树
├── openblas-out\               OpenBLAS install 输出
├── openblas-mlx\               已整形为 MLX 需要的布局
├── json\                       3.11.3
├── cccl\                       v3.1.3
├── fmt\                        12.1.0
├── NVTX\                       v3.1.1
├── cudnn-frontend\             v1.16.0
├── dlfcn-win32\                v1.4.2
└── logs\                       构建日志
```

## 版本基线（对应 ollama 0.40.21）

| 组件 | 版本 | 来源 |
|---|---|---|
| ollama | `cd8d1a5e`（上游 `e0e7301` + 2 个提交） | v0 分支 gitlink |
| llama.cpp | `1c0ffc1a`（ollama 锁定 `b12973`） | v0 分支 gitlink |
| MLX | `6a4891e5b` | v0 分支 gitlink |
| MLX-C | `6127cbab`（ollama 锁定 `a26f2d584`） | v0 分支 gitlink |
| CUTLASS | `c58b0c81`（v4.4.2 + sm75 修复） | v0 分支 gitlink |
| OpenBLAS | `62bcfb0d`（v0.3.33） | v0 分支 gitlink |
| json | `880b3b2b`（3.11.3） | v0 分支 gitlink |
| cccl | `v3.1.3`（摊平在 `cccl/` 下） | v0 分支树 |
| fmt | `407c905e`（12.1.0） | v0 分支 gitlink |
| NVTX | `6230bdf7`（v3.1.1） | v0 分支 gitlink |
| cudnn-frontend | `be6c079b`（v1.16.0） | v0 分支 gitlink |
| dlfcn-win32 | `3b52e651`（v1.4.2） | v0 分支 gitlink |

## ⚠️ 本目录内对源码的三处改动

### 1. `ollama\cmake\local.cmake`（约 613 行后）

新增 10 个变量到嵌套 MLX 构建的转发白名单：

```cmake
foreach(_arg IN ITEMS
        FETCHCONTENT_SOURCE_DIR_OPENBLAS
        FETCHCONTENT_SOURCE_DIR_JSON
        FETCHCONTENT_SOURCE_DIR_CUTLASS
        FETCHCONTENT_SOURCE_DIR_CCCL
        FETCHCONTENT_SOURCE_DIR_FMT
        FETCHCONTENT_SOURCE_DIR_NVTX3
        FETCHCONTENT_SOURCE_DIR_CUDNN
        FETCHCONTENT_SOURCE_DIR_DLFCN-WIN32
        FETCHCONTENT_FULLY_DISCONNECTED
        MLX_USE_CCACHE)
    ollama_append_cache_arg_if_set(_cmake_args ${_arg})
endforeach()
```

**为什么必须改**：`local.cmake` 原本只转发 MLX / MLX-C / LLAMA_CPP / XGRAMMAR 四个
`FETCHCONTENT_SOURCE_DIR_*`。MLX 自己的依赖不在列表里，会去联网下载——而本机直连
GitHub 克隆超时、release 资源 URL 被墙，必然失败。
`CMAKE_TOOLCHAIN_FILE` 不会被 `ExternalProject` 的 `CONFIGURE_COMMAND` 继承（试过，无效）。

### 2. `cutlas\include\cute\stride.hpp`（分支 `lucloner/TU102`，提交 `c58b0c8`）

修复 MSVC 的 `error C3545`：

```cpp
// 改前
using Seq = typename Lambda::template seq<Shape>;
// 改后
using Seq = decltype(Lambda::make_seq(Shape{}));
```

两个 `CompactLambda` 特化各加静态 `make_seq()`。这是 MLX 能在 Windows 上编过的关键。

### 3. `ollama\model\renderers\renderer.go`（qwen3.5 / tev1 分支）

给 `Qwen35Renderer` 打开 `alwaysRenderAssistantThinkBlock`：

```go
case "qwen3.5", "tev1":
    renderer := &Qwen35Renderer{isThinking: true, alwaysRenderAssistantThinkBlock: true, emitEmptyThinkOnNoThink: true, useImgTags: RenderImgTags}
```

**为什么必须改**：qwen3.5 的生成轮 prefill 末尾总带 think block，但上游 chat template
在回放已完成的 assistant 轮次时把它剥掉了。回放 prompt 与 KV cache 里的 token
在第一个 assistant 轮次处**分叉**，破坏 prompt cache 的公共前缀匹配，runner 只能
每次后续请求都退化成全量 prefill。

**注意**：上游 fix 提交 `215629609` **不能直接 `git apply` 到 v0** —— v0 的 case 是
`case "qwen3.5", "tev1":`，v9 是 `case "qwen3.5":`，上下文不匹配。上面的改动是
**手工移植**的，并保留了 v0 特有的 `tev1` 合并语义（tev1 与 qwen3.5 共用同一个
`Qwen35Renderer`，所以修复同时作用于两者）。

回归测试在 `ollama\model\renderers\qwen35_test.go`
（`TestQwen35RendererReplaysAssistantThinkBlock`）。

完整分析见 [`docs\qwen35-think-block-cache-replay.md`](docs/qwen35-think-block-cache-replay.md)。

## 构建脚本做的事

1. 加载 VS2022 x64 环境
2. 设置 CUDA **13.3**、cuDNN v9.13、`CL=/utf-8`、`GOPROXY=goproxy.cn`、`CMAKE_GENERATOR=Ninja`
3. 把 `C:\msys64\ucrt64\bin` **追加**到 PATH 末尾（Go cgo 用）
4. 检查 11 个 vendored 依赖是否齐全
5. 若 `openblas-mlx` 不存在 → 调 `build_openblas_local.bat` 从源码编译
6. 在 `build\mlx_cuda_v13\_deps\openblas-src` 建目录联接
7. 清理陈旧的 `*-subbuild` 缓存
8. CMake 配置（8 个 `FETCHCONTENT_SOURCE_DIR_*` 全部指向本目录）
9. 全量编译
10. 备份旧安装 → 部署到 `D:\Model\ollama_opt_v0`
11. 验证版本与两个后端 DLL

## 三个必经的环境坑（已固化进脚本）

| # | 现象 | 根因 |
|---|---|---|
| 1 | 每个 `.cu` 报 `fatal error C1004` | **CUDA v13.0 的 CCCL 有 58 个头文件是二进制垃圾**（v13.3 为 0）→ 必须用 v13.3 |
| 2 | `error C2001: 常量中有换行符` | 代码页 936 误解析 UTF-8 字面量 → `CL=/utf-8`（用环境变量而非 `CMAKE_CXX_FLAGS`，才能被嵌套构建继承） |
| 3 | `windres.exe` 报错 | MSYS2 在 PATH 前面抢占了 cmake/ld/windres → 追加到**末尾** |

## 另外两个坑

| # | 现象 | 根因 |
|---|---|---|
| 4 | `LNK1181: version.cpp.obj` 不存在 | **`MLX_USE_CCACHE=ON`**，ccache 返回成功却不写 obj → `-DMLX_USE_CCACHE=OFF`（`GGML_CCACHE` 管不到 MLX） |
| 5 | `Could not resolve runtime dependencies: openblas.dll` | `mlx.dll` 导入表写 `openblas.dll`，目录里只有 `libopenblas.dll` → 两个名字都提供 |

## 排查

| 现象 | 位置 |
|---|---|
| 依赖缺失 | 脚本 `[1/7]` 阶段会列出具体哪个 MISSING |
| 配置失败 | `logs\configure.log` |
| 编译失败 | `logs\build.log`，搜 `FAILED` |
| OpenBLAS 失败 | `openblas-build\build.log` |

```powershell
Select-String -Path D:\src\ollama_build\v0\logs\build.log -Pattern "FAILED"
```

## 还原源码改动

```powershell
git -C D:\src\ollama_build\v0\ollama     checkout cmake/local.cmake
git -C D:\src\ollama_build\v0\ollama     checkout model/renderers/renderer.go model/renderers/qwen35_test.go
git -C D:\src\ollama_build\v0\cutlas     checkout main
```
