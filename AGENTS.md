# AI-HANDOFF · DSH-Root-Bridge 面具（Magisk）适配版

> 新会话只读本文件即可开工。全局规则（`/root/.dsh/AGENTS.md`）已自动注入，本文件只补项目事实。

## 目标

DSH Root Bridge 的**面具（Magisk）适配发布版**：从上游 `KunLunZhu/DSH-Root-Bridge` fork，做成 Magisk 可刷模块。当前已到 **v3.17.2-magisk**，产物已出。新会话接到「继续面具适配 / 改 XX / 发新版」类任务时按本文件执行。

## 路径

| 用途 | 路径 |
| --- | --- |
| 源码 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/工程源码/` |
| 发布产物 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/安装包/` |
| 分析数据 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/分析数据/` |
| 路径入口 | `工程源码/lib/paths.sh`（业务逻辑禁写死路径） |

产物命名：`DSH-Root-Bridge-v<版本>-magisk.zip`，放 `安装包/`。

## 面具适配的核心差异（改任何代码前必须知道）

适配版与上游通用版（KernelSU/SukiSU）的三处不同，全部体现在脚本逻辑里：

1. **状态目录**：`/data/adb/dsh_root_bridge`（上游用 app 私有目录 `.dsh-root.v3/`）
2. **busybox**：走 `/data/adb/magisk/busybox`（探测顺序见 `lib/paths.sh`）
3. **WebUI 只读**：面具里 WebUI 不能直接执行变更命令，状态由后台镜像到 `webroot/`，变更一律走 `dsh-root` / `dsh-apply`

配套事实：

- `customize.sh` 用 `set_perm` 逐个设 0755/0644（面具环境特性）
- 版本一律带 `-magisk` 后缀：`module.prop` 的 `version=vX.Y.Z-magisk`
- 引擎侧验证 root 桥：`dsh-root 'id'` 应返回 `uid=0(root)`，上下文 `u:r:magisk:s0`

## 构建流程（一键顺序）

```sh
cd /sdcard/Download/DSH-Go/.DSH-Root-Bridge/工程源码

# 1. 改了 helper 源码才需要（musl 静态编译，默认 aarch64）
sh scripts/build-helper.sh

# 2. 升版本（同步：module.prop / README.md / customize.sh 文案 / webroot 徽标 + app.js/style.css 的 ?v=）
#    update.json 面具版没有，set-version/check-version 会自动跳过，别新建
node scripts/set-version.js vX.Y.Z CODE
node scripts/check-version.js

# 3. 全量测试（Node 18+；shell 测试需 mksh + shellcheck）
node tests/shell-syntax.test.js
node tests/worker-units.test.js
node tests/path-discovery.test.js
node tests/prompt-plugin.test.js
node tests/app-groups.test.js
node tests/chroot-boundary.test.js
node tests/dsh-run-proot.test.js
node tests/txn-reconcile.test.js
node tests/uninstall-ownership.test.js
node tests/version-consistency.test.js
node tests/webui-persistent-shell.test.js
node tests/webui-log-render.test.js
node tests/audit-log.test.js
node tests/audit-chain.test.js
node tests/accel-policy.test.js
node tests/queue-lanes.test.js
node tests/fake-links-cache.test.js
node tests/boot-guard.test.js
node tests/worker-log-rotate.test.js
node tests/worker-idle-wake.test.js

# 4. 打包 zip：37 个运行时文件 + bin/dsh-chroot-helper(755) + DEVELOPMENT.md + tests/ + scripts/(3个) + src/dsh-chroot-helper.c
#    校验 zip 完整性与权限（lib/*.sh 必须 644，helper 必须 755）
```

## 红线（动了就出事）

- **单 worker**：root/chroot/txn 必须同一 worker 串行，禁止并发、禁止第二个 worker
- **WebUI 持久 shell**：命令字符串顶层禁 `exit`/`exec`（会杀死 SukiSU 持久 shell）；返回非 0 要包子 shell
- **提示词写 YAML**：新建 profile 的 `cordis.patch.yml` 模板末尾有一行 `[]`，追加 `- insert:` 前必须先删这行，否则 DSH 启动直接挂；卸载只删模块自己那两行
- **降权边界**：chroot 降权前只执行模块自带 `bin/dsh-chroot-helper`，不跑 rootfs 的 `setpriv`/`env`/`readlink`；root 模式的 seccomp/dumpable 步骤不许删
- **umask**：`dsh-rootd.sh` 必须 022（队列输出文件 App UID 要读），其余生命周期脚本 077
- **路径**：业务逻辑禁写死包名/`/data/user/0/...`/`/data/adb/magisk/busybox`，一律走 `lib/paths.sh`

## 引擎侧纪律（本机特有）

- 引擎目录只读：`/opt/dsh`、`/root/.dsh`、`~/rootctl`、`/data/adb/dsh_root_bridge*`
- root 桥命令：写脚本文件 + `timeout 15`；禁大文件 `cp`/`dd`（桥单槽串行，会堵死）；禁对 `/data`、`/proc`、`/sys`、`/sdcard` 全盘扫描
- 装系统应用要先备份 + 回滚脚本 + 逐条确认；本模块自身刷入由用户在 Magisk 管理器操作，AI 只打包

## 已知坑

- 测试机内核 `unshare -p`/`unshare -U` 返回 EINVAL：namespace 不可当验收依赖，边界靠 helper + seccomp + dumpable
- `fake-links-cache.test.js` 在 proot 下可能 EPERM：用 `dsh-chroot` 跑
- 版本号不一致是最常见翻车点：改完必跑 `check-version.js`
- WebUI 改文案：说明放 `.info-btn` + `#helpSources`，不放开头长说明块；`refreshStatus` 里禁重渲染日志

## 交付

1. zip 放 `安装包/`，命名带 `-magisk` 与时间戳风格保持一致
2. 报告三件事：测试全绿 / 版本一致性通过 / 真机未实测项明确标注（发布前真机验收清单在 `DEVELOPMENT.md` 末尾，未跑就写「未实测」）
3. 不自动上传 GitHub，等用户说「上传」

## 当前状态

v3.17.2-magisk 已完成（修复新 profile 提示词写入写坏 YAML 的问题）。git 最近提交：修复发布前检查 → 统一内部版本引用 → 面具适配 → v3.11.0 首包。
