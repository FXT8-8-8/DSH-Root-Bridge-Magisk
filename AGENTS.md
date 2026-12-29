# AI-HANDOFF · DSH-Root-Bridge 面具（Magisk）适配版

> 新会话只读本文件即可开工。全局规则（`/root/.dsh/AGENTS.md`）已自动注入，本文件只补项目事实。

## 一键跟版（用户只发本仓库链接）

用户把本仓库链接甩过来（或只说「跟版」）即视为授权执行完整跟版，**不再追问上游地址、目标版本、是否要跑**。上游信息全部读 `.adapt/upstream.json`：`base_version` 是当前面具版对应的上游版本，取 `upstream_latest_api` 比对最新 release，相同就回一句「已是最新」，不同才继续跑。跑完只报版本号、zip 路径、sha256、体检结果。产物不自动上传，等用户单独说「上传」。


## 目标
DSH Root Bridge 的**面具（Magisk）适配发布版**：从上游 `KunLunZhu/DSH-Root-Bridge` fork，做成 Magisk 可刷模块。当前已到 **v3.19.0-magisk**（基线上游 v3.19.0）。新会话接到「继续面具适配 / 跟上游新版 / 发新版」类任务时按本文件执行。

## 路径

| 用途 | 路径 |
| --- | --- |
| 源码 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/工程源码/` |
| 发布产物 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/安装包/` |
| 分析数据 | `/sdcard/Download/DSH-Go/.DSH-Root-Bridge/分析数据/` |
| 路径入口 | `工程源码/lib/paths.sh`（业务逻辑禁写死路径） |
| 跟版记忆点 | `.adapt/upstream.json`（上游仓库/最新版基线/面具改动清单；以 `.` 开头故不进发布包） |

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

# 4. 打包（上游 v3.18.0 起改用官方脚本，文件清单取自 git 索引，工作树必须干净）
#    zip 时间戳取 git log -1 --format=%ct；本机时钟与提交时间不一致时重复构建字节会变，
#    所以发布前固定 SOURCE_DATE_EPOCH（= 发布时间），可复现。
#    /sdcard 挂载是 noexec，tests/test-runner 与 package-release 要校验执行位：
#    打包/跑测一律在 /root/workspace 下的构建树里做（git archive master | tar -x），别在 /sdcard 工作副本直接跑。
SOURCE_DATE_EPOCH=<发布时间戳> python3 scripts/package-release.py --output ../安装包/DSH-Root-Bridge-<version>.zip
#    同时产出 <zip>.sha256；lib/*.sh=644、helper=755 由脚本自检，重复构建字节一致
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

v3.19.0-magisk 已完成（跟到上游 v3.19.0，commit `dd504ff`，父为上游 tag `v3.19.0`）。v3.19.0-magisk 成品包：`安装包/DSH-Root-Bridge-v3.19.0-magisk.zip`（475488 字节、73 个文件，sha256 `7e6d5ccf…8cf51`，固定 `SOURCE_DATE_EPOCH` 重复构建字节一致）。执行位已对齐上游（`scripts/*.js`、`client/lib.sh`、`tests/device-*.sh` 为 755）。

上游 v3.19.0 带来的变化（跟版时要关注）：普通 proot 启动也能认出 DSH Go（不再要求 `dev-view`，改成要求 `rootfs/root`）；root 通道固定到 `$ROOTFS/root/.dsh-root.v3`；旧 dev-view 通道由 `migrate_legacy_channel` 自动搬家；客户端 `client/lib.sh` 兼容 `/dev/.dsh-root.v3` 回退；卸载清新旧两份通道；Chroot 收尾分批重试 + `timing` 分段耗时；App 主进程改选最小 PID；`lib/paths.sh` 新增 `dsh_elapsed_ms` / `dsh_timing_add`；新增测试 `tests/channel-path.test.js`、`tests/chroot-cleanup.test.js`（`run-all.sh` 自动收集）。

面具侧改动点（本版已全部落地）：状态目录 `/data/adb/dsh_root_bridge`、busybox 走 `/data/adb/magisk`、`lib/webstatus.sh` 镜像状态到 `webroot/`、WebUI 只读、`module.prop` 无 `updateJson`、`lib/worker-sync.sh` 的 App 域排除项改成 `u:r:magisk:s0`、`tests/device-live-check.sh` 的 8 处 KSU 路径换成面具路径。本版上游未新增 WebUI 写控件、未新增 `STATUS_CMD` 字段，checklist 第 5、6 条沿用不动。

跟版踩坑记录：上游 v3.19.0 的 `README.md`/`README_EN.md`/`CHANGELOG.md` 会把 `-magisk` 段整段删掉（上游自己不带面具段），三方合并后版本号行和「安装」两处仍冲突，需要手工补 `-magisk` 说明；`README_EN.md` 建议直接用上游版 + 脚本化替换（路径、平台徽标、版本行、安装步骤、卸载/排障措辞）重生成，比手工挑冲突稳。`client/accel.sh` 有既有 bashism（`local -a`、数组），`sh -n` 必报，非本次引入，CI 用 mksh 跑。

## 跟上游新版的标准动作（v3.17.2 → v3.18.0 实测流程）

1. 下上游两个 release zip：目标版 NEW、适配层基线 BASE，按 GitHub API 的 `digest` 核对 sha256。
2. 建两个 git 库：`basegit` 先提交 BASE 再提交 NEW；`adapt` 提交当前面具版。
3. `git replace --graft <adapt> <BASE提交>` 把适配层挂到基线下，然后 `git checkout -b vX.Y.Z <NEW提交>` + `git cherry-pick <adapt>`，适配层会自动重放到新版上，只剩版本号字面量冲突。
4. 冲突口径：`module.prop` 取面具侧（id=`dsh_root_bridge`、无 `updateJson`、描述补面具说明）；`customize.sh`/`lib/worker-sync.sh`/`share/root-bridge-prompt.js`/`webroot/index.html` 的版本串保留 `-magisk` 侧，随后由 `set-version.js` 统一；`share/root-bridge-prompt.txt` 用上游正文 + 面具 context 句（补 `u:r:magisk:s0`）。
5. 新版 WebUI 若加了「写」控件，必须同步进 `webroot/app.js` 的 `applyMagiskReadOnly()`：本次补 `btnSaveChrootTimeout`、`btnSaveFileLimit`、`chrootTimeoutInput`/`fileLimitInput` 等 9 个输入框 `readOnly`、带写语义的 `data-*` 快捷 chip 置灰；主题/字体/视图/筛选这类本地偏好保持可用。
6. 新版 `STATUS_CMD` 若加了字段，`lib/webstatus.sh` 必须补同名镜像输出，否则面具网页读不到：本次补 `chroot_timeout`、`file_limit_kb`。
7. 上游新测试里硬编码 `/data/adb/dsh-ksu-bridge` 的（本次 `tests/device-live-check.sh` 6 处）改成 `/data/adb/dsh_root_bridge`；`tests/shell-syntax.test.js` 清单加 `lib/webstatus.sh`。
8. 面具版不带 `update.json`：`scripts/package-release.py` 的 `REQUIRED` 去掉它，`tests/package-release.test.js` 改为断言「不得打包 update.json」；补 `.github/workflows/webui-tests.yml`（`tests/test-runner.test.js` 会读，内容照上游，打包时自动排除点开头目录）。
9. 原生 helper 直接用上游 NEW 包里的 `bin/dsh-chroot-helper`（aarch64 静态，已含新 seccomp 白名单），不要自己重编；本地跑 helper 测试用 `cc -O2 -Wall -Wextra -o /tmp/dsh-helper-host src/dsh-chroot-helper.c`，配 `DSH_TEST_HELPER` + `DSH_TEST_REQUIRE_HELPER=1`。
10. 收尾顺序：`set-version.js` → `check-version.js` → `sh tests/run-all.sh` 全绿 → commit → `package-release.py`。
