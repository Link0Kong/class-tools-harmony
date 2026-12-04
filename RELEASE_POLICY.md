# 发布与变更登记

日常任务完成代码修改、必要验证和源码同步后，只给实际改动的发布单元追加简短中文说明。保留原有内容，使用稳定任务 ID、真实提交和测试证据。需要时运行本机开发构建。正式打包、分发、部署、升级版本号和写发布历史均须用户明确确认。

从工作区根目录运行 `python -X utf8 web/deploy/version_manager/client.py append harmony --id 任务编号 --note "更新说明" --commit 仓库=完整SHA --evidence "验证结果"`。多仓提交可重复传入 `--commit`。登记失败保留 outbox，使用 `client.py replay` 重放。项目键、兼容登记和恢复见工作区 `web/deploy/version_manager/README.md`。交付时列出登记 ID、测试、未提交项和发布状态。

调试验证复用 DevEco Studio、Hvigor 和当前 SDK。发布后按交付渠道及应用市场各自的回执登记。

已有 APP 可用 `scripts/build.ps1 -VerifyApp 文件.app` 检查整包签名。商店候选保留 Hvigor 生成的原始包结构，核对外层签名证书、授权描述和模块信息。本机交付另验每个 HAP/HSP 的签名。
