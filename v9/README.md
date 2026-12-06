# Ollama v9 构建（自包含）

## 特点

**完全自包含**：所有源码、依赖、构建产物都在 `D:\src\ollama_build\v9` 内。
除已安装的工具链外，不读取任何 `D:\src` 之外的源码。

## 相对上游原版增加的特性

本分支 `lucloner/v0.40.21/v9` 基于上游 `ollama v0.40.21`（`e0e730131`），
比上游多 **6 个提交、36 个文件、+2368 行 / -120 行**：

```
21236e4fa cmake: forward the CUDA toolchain to the nested MLX build
a737c4f7c llama/compat: pin the compat patches to LF line endings
65f65e4bb llama/compat: regenerate the patches against the merged llama.cpp
23c6fd4a4 llm: fall back to layer split for architectures llama.cpp cannot shard
057e86eec mlxrunner: port MLX tensor parallelism onto 0.40.21
7e528abaa cmake:
```

### 一、MLX 张量并行（TP）——v9 的核心

移植自 MLX 的分布式实现，让单个 qwen3.5 模型跨多张 GPU 跑：

| 特性 | 位置 | 说明 |
|---|---|---|
| **TP 模型实现** | `mlxrunner/model/qwen3_5/tensor_parallel.go`（新增 +210 行） | 按 TP 秩切分权重，构造 sharded linear 层 |
| **TP 单元测试** | `mlxrunner/model/qwen3_5/tensor_parallel_test.go`（新增 +50 行） | 覆盖切分与聚合逻辑 |
| **分布式运行时** | `mlxrunner/nn/distributed.go`（新增 +120 行） | 集合通信原语（all-reduce / all-gather）封装 |
| **NCCL 通信层** | `mlx/distributed.go`（新增 +95 行） | Go 侧 NCCL 绑定与张量同步 |
| **CUDA 同步支持** | `mlx/cuda.go`（新增 +50 行） | 流同步与显存管理 |
| **切分工具** | `mlx/slice.go`（+14 行）、`mlx/stream.go`（+16 行） | 沿指定维度切分 / 拼接张量 |
| **TP 探针** | `mlxrunner/tpprobe/main.go`（新增 +207 行） | 独立工具，验证 TP 链路是否连通 |
| **分布式探针** | `mlxrunner/distributedprobe/main.go`（新增 +101 行） | 独立工具，验证 NCCL 集合通信 |
| **服务端调度** | `mlxrunner/server.go`（+97 行）、`mlxrunner/runner.go`（+91 行）、`mlxrunner/client.go`（+277 行） | 多副本 TP 客户端/服务端编排 |
| **模型层适配** | `mlxrunner/model/flint/flint.go`（+87 行）、`flint/moe.go`（+48 行）、`qwen3_5/qwen3_5.go`（+93 行）、`model/linear.go`（+34 行） | MoE / linear 层在 TP 下的切分规则 |

配套的 **MLX 侧 NCCL 后端**（`v9/mlx`，分支 `lucloner/mlx-v0.32.5-windows-nccl`，
4 文件 +168 行 / -54 行）：

| 文件 | 改动 |
|---|---|
| `mlx/distributed/nccl/nccl.cpp` | NCCL 通信实现（+197 行） |
| `mlx/distributed/nccl/CMakeLists.txt` | Windows 下的 NCCL 链接配置（+8 行） |
| `mlx/backend/cuda/jit_module.cpp` | Windows JIT 模块加载兼容（+12 行） |
| `mlx/stream.cpp` | 流同步适配（+5 行） |

### 二、架构级回退：TP 不可用时退回 layer split

| 特性 | 位置 | 说明 |
|---|---|---|
| **按架构判断能否分片** | `llm/llama_server.go`（+156 行） | llama.cpp 无法分片的架构（MoE 专家路由等）自动退回 layer split，而非直接失败 |
| **回退判定测试** | `llm/llama_server_test.go`（+150 行）、`llm/status_test.go`（+14 行） | 覆盖回退路径 |
| **状态上报** | `llm/status.go`（+9 行） | 向 API 暴露实际使用的切分模式 |

### 三、llama.cpp 兼容补丁

| 特性 | 位置 | 说明 |
|---|---|---|
| **本地特性补丁** | `llama/compat/002-local-features.patch`（新增 +295 行） | 移植到 0.40.21 的本地增强 |
| **钩子补丁** | `llama/compat/001-llama-cpp-hooks.patch`（+12 行） | 供 ollama 侧注入运行时钩子 |
| **补丁说明** | `llama/compat/README.md`（+8 行） | 记录补丁用途与适用范围 |
| **行尾固定** | `.gitattributes`（+5 行） | 补丁固定为 LF，避免 Windows 下 `git apply` 因 CRLF 失败 |

### 四、qwen3.5 think block 历史回放

与 v0 同源的修复，移植到 0.40.21：

| 特性 | 位置 |
|---|---|
| **保留 assistant think block** | `model/renderers/renderer.go`（+8 行） |
| **回归测试** | `model/renderers/qwen35_test.go`（+78 行） |

### 五、构建与运行时基建

| 特性 | 位置 | 说明 |
|---|---|---|
| **离线依赖转发** | `cmake/local.cmake`（+24 行） | 嵌套 MLX 构建转发 `FETCHCONTENT_SOURCE_DIR_*` 等，不联网 |
| **CUDA 工具链转发** | `cmake/local.cmake` | 向嵌套构建转发 `CUDAToolkit_ROOT`，并钉死 `CMAKE_CUDA_COMPILER` |
| **MLX 构建入口** | `cmake/mlx/CMakeLists.txt`（+21 行） | MLX payload 的安装与依赖收集 |
| **环境变量** | `envconfig/config.go`（+14 行） | 新增 TP 相关配置项 |
| **运行时发现** | `discover/runner.go`（+8 行） | 识别 TP 运行时 |
| **调度流水线** | `mlxrunner/pipeline.go`（+20 行）、`scheduler.go`（+1 行） | TP 场景的调度适配 |
| **MLX-C carry 补丁** | `v9/mlx-c`（4 文件 +14 行） | 跟随 ollama 0.40.21 的接口变更 |

### 六、llama.cpp 侧的本地增强

`v9/llama.cpp`（分支 `lucloner/v0.40.21/v9`）除合并 upstream master（`489b7443e`）外，
还带一个本地提交：

| 特性 | 提交 | 说明 |
|---|---|---|
| **NVLink peer-copy 统计** | `c5323d828` | 打印 NVLink 点对点拷贝统计，便于诊断 TP 跨卡带宽 |
| **CTRL_CLOSE_EVENT 优雅退出** | 同上 | 控制台关闭窗口时正确清理，避免残留进程锁住 DLL |

## 怎么跑

```powershell
D:\src\ollama_build\v9\build_ollama_v9.bat
```

- 不需要管理员权限
- 耗时 30-60 分钟，别关窗口
- 日志：`D:\src\ollama_build\v9\logs\`
- 部署：`D:\src\ollama_build\v9\out`

## 目录结构

```
D:\src\ollama_build\v9\
├── build_ollama_v9.bat         主构建脚本
├── build_openblas_local.bat    从源码编译 OpenBLAS（产物落在本目录）
├── ollama\                     ollama 源码（v0.40.21，已打 local.cmake 补丁）
├── llama.cpp\                  4ef14dc0（v9 分支 checkout）
├── mlx\                        3e2274b2（分支 lucloner/mlx-v0.32.5-windows-nccl）
├── mlx-c\                      6127cbab（mlx-c carry 补丁）
├── cutlas\                     c58b0c81（分支 lucloner/TU102）
├── openblas\                   OpenBLAS 0.3.33 源码
├── openblas-build\             OpenBLAS CMake 构建树
├── openblas-out\               OpenBLAS install 输出
├── openblas-mlx\               已整形为 MLX 需要的布局
├── json\                       3.11.3
├── cccl\                       v3.1.3（include/ 与 lib/ 直接摊平在 cccl/ 下）
├── fmt\                        12.1.0
├── NVTX\                       v3.1.1
├── cudnn-frontend\             v1.16.0
├── dlfcn-win32\                v1.4.2
└── logs\                       构建日志
```

## 版本基线（对应 ollama 0.40.21）

| 组件 | 版本 | 来源 |
|---|---|---|
| ollama | `21236e4f`（上游 `e0e7301` + 6 个提交） | v9 分支 gitlink |
| llama.cpp | `4ef14dc0`（ollama 锁定 `b12973`，v9 另合并 upstream master） | v9 分支 gitlink |
| MLX | `3e2274b2`（ollama 锁定 `6a4891e5b`，v9 另带 NCCL 后端） | v9 分支 gitlink |
| MLX-C | `6127cbab`（ollama 锁定 `a26f2d584`） | v9 分支 gitlink |
| CUTLASS | `c58b0c81`（v4.4.2 + sm75 修复） | v9 分支 gitlink |
| OpenBLAS | `62bcfb0d`（v0.3.33） | v9 分支 gitlink |
| json | `880b3b2b`（3.11.3） | v9 分支 gitlink |
| cccl | `v3.1.3`（摊平在 `cccl/` 下） | v9 分支树 |
| fmt | `407c905e`（12.1.0） | v9 分支 gitlink |
| NVTX | `6230bdf7`（v3.1.1） | v9 分支 gitlink |
| cudnn-frontend | `be6c079b`（v1.16.0） | v9 分支 gitlink |
| dlfcn-win32 | `3b52e651`（v1.4.2） | v9 分支 gitlink |

## ⚠️ 本目录内对源码的两处改动

### 1. `ollama\cmake\local.cmake`（约 613 行后）

**改动 1a**：新增 10 个变量到嵌套 MLX 构建的转发白名单：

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

**改动 1b**：MLX 的 CUDA 分支补上 CUDA 工具链转发，并钉死编译器：

```cmake
# MLX 分支（原来只有 llama.cpp 分支调用了它）
ollama_append_cuda_toolkit_args(_mlx_cuda_args ${_backend})

# ollama_append_cuda_toolkit_args 内部新增
set(_nvcc "${_cuda_root}/bin/nvcc.exe")
if(EXISTS "${_nvcc}")
    set(${output} ${${output}} "-DCMAKE_CUDA_COMPILER=${_nvcc_value}" PARENT_SCOPE)
endif()
```

**为什么必须改**：只给 `CUDAToolkit_ROOT` 不够——CMake 找编译器仍然走 PATH，而
`vcvars64` 会把注册表里装的 CUDA **v10.2** 排在前面。那个 nvcc 不支持 VS2022，
遇到 MLX 预设传的 `-t 2` 直接报 `nvcc fatal : Unknown option '-t'`，
嵌套 configure 在 `check_language(CUDA)` 阶段就失败。

### 2. `cutlas\include\cute\stride.hpp`（分支 `lucloner/TU102`，提交 `c58b0c8`）

修复 MSVC 的 `error C3545`：

```cpp
// 改前
using Seq = typename Lambda::template seq<Shape>;
// 改后
using Seq = decltype(Lambda::make_seq(Shape{}));
```

两个 `CompactLambda` 特化各加静态 `make_seq()`。这是 MLX 能在 Windows 上编过的关键。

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
10. 备份旧安装 → 部署到 `D:\src\ollama_build\v9\out`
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
Select-String -Path D:\src\ollama_build\v9\logs\build.log -Pattern "FAILED"
```

## 还原源码改动

```powershell
git -C D:\src\ollama_build\v9\ollama     checkout cmake/local.cmake
git -C D:\src\ollama_build\v9\cutlas     checkout main
```
