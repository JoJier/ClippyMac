# 小夹 ClippyMac

在 Apple 芯片 Mac 上运行的非官方桌面回形针助手。Swift、AppKit 和 SwiftUI 负责桌面交互，llama.cpp 负责本地中文聊天。支持 macOS 14 及以上版本。

## 桌面操作

- 单击小夹打开聊天，双击播放一个动作，按住拖动可以改变位置。右键菜单可以调节大小、音效和跟随鼠标等选项。
- 按 Return 发送，Shift + Return 换行。中文输入法正在选字时，回车先交给输入法。
- 试试输入「折纸飞机」「骑车」「敲玻璃」，或打开「动作集」浏览 43 个动作。动作口令由本机处理。
- 「历史」可以搜索对话全文、继续聊天或将单段记录移到废纸篓。「新对话」保留旧记录。重新打开应用时，默认恢复最近一段本地 Qwen 会话。
- 点击上方的模型名称可切换聊天方式。切换模式会另开一段对话。找不到模型时可以使用内置的简单互动。

## 聊天和隐私

默认模型为 Qwen3 0.6B Q4_K_M，模型文件约 397 MB。推理通过独立的 CPU 进程按需运行，每次回复结束后进程退出。聊天不需要 API 密钥，也不在后台启动网络服务。模型失败时不会自动改用云端。小模型适合简短聊天，回答和记忆可能有误。

每条已发送消息及完成的回复都写入本机的 `~/Library/Application Support/ClippyMate/Conversations/`，每段一个明文 JSON 文件。目录权限为 0700，文件权限为 0600。应用没有额外加密，请注意电脑备份、系统账户和废纸篓的访问权限。未发送的草稿不会写入。对话历史可全文查找，模型回复只带入当前会话最近至多四轮问答，过长的上下文会截短。

可选的 Apple 智能模式取决于系统支持及语言设置。可选的 Codex AI 模式需要本机已有 Codex 并已登录，发送时会将该会话的当前输入和最近至多四轮问答交给 OpenAI，可能消耗账户额度。本地会话不会自动转给它。

## 从源代码构建

需要 Apple 芯片 Mac、支持 macOS 14 或更高版本的 Xcode 命令行工具、Git、Python 3.9+、FFmpeg。首次准备动画、推理源码和模型需要网络。构建目录、动画素材、模型、会话和账户信息均未随源码上传。

```bash
python3 Scripts/prepare_assets.py
./Scripts/download_model.sh
./build.sh
open build/小夹.app
```

- 动画脚本从 npm 获取 clippyjs 0.1.0，核对 SHA-512，只解析数据。可用 `--archive /path/to/clippyjs-0.1.0.tgz` 读取已有包。若 FFmpeg 不在 PATH 中，用环境变量 `FFMPEG` 指定可执行文件。
- 构建脚本从 node-llama-cpp 3.15.0 源码包提取 llama.cpp b7698 的 Git 快照并核对哈希，不需要安装 Node.js。也可以设置 `LLAMA_BUNDLE` 指向该版本的 gitRelease.bundle。程序使用 Accelerate 和四个 CPU 线程，构建结束后在本机临时签名。
- 下载脚本核对模型的 SHA-256，也可以把已下载的 GGUF 文件路径作为参数。程序先查找应用同级的 `Models/Qwen3-0.6B-Q4_K_M.gguf`，再查找 `~/Library/Application Support/ClippyMate/Models/`。若采用第一种布局，移动应用时请一同移动 Models 文件夹。
- 图标为可选项。运行下面的测试后，可执行 `iconutil -c icns build/tests/Clippy.iconset -o Resources/Clippy.icns`，然后再次构建。

## 验证

```bash
./test.sh
CLIPPY_TEST_MODEL="$HOME/Library/Application Support/ClippyMate/Models/Qwen3-0.6B-Q4_K_M.gguf" ./test.sh
```

第一条命令验证动画、音效、窗口布局、中文输入法、历史读写、损坏记录隔离，以及不同聊天方式的上下文隔离。第二条还用真实本地模型测试跨会话恢复后的问答，需要先构建推理程序。推理结果存在随机性。测试使用临时记录，不读取个人聊天内容。

## 资源和致谢

小夹是个人项目，与 Microsoft 无隶属关系。Clippit、角色、动画及音效权利属于 Microsoft 和相应权利人。素材只在本机构建时准备。上游代码许可不涵盖角色和媒体，详情见 [资源说明](Resources/Credits.txt) 和 [上游许可](Resources/LICENCE.txt)。

- [clippyjs 0.1.0](https://www.npmjs.com/package/clippyjs/v/0.1.0)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) 与 [源码包](https://www.npmjs.com/package/node-llama-cpp/v/3.15.0)
- [Qwen3-0.6B](https://huggingface.co/Qwen/Qwen3-0.6B) 与 [Unsloth 的 GGUF 量化文件](https://huggingface.co/unsloth/Qwen3-0.6B-GGUF)
