# Changelog

## [v4.2.0] - 2026-12-03

- **iOS IPA 自动更新源（SideStore / AltStore，与 Mimi Money 相同机制）**：新增官方软件源 `https://qingtian6325-lang.github.io/mahjong/sidestore/apps.json` 与一键订阅引导页 `sidestore/index.html`，每次 GitHub Actions 构建 IPA 后自动同步版本号、build 号与精确包大小，SideStore 自动提醒并一键无损升级。
- **App 内置自动更新检测与版本面板**：启动时静默检查最新版本，在大厅与设置页显示新版本提示、更新说明、`版本 X.Y.Z (build N)` 实时信息，并支持一键跳转 SideStore 订阅更新源或复制源地址。
- **Native Build 号自动对齐**：CI 构建自动注入 `CFBundleVersion = GITHUB_RUN_NUMBER` 并与 `sidestore/apps.json` 的 `buildVersion` 严格同步，确保同版本热修复也能被 SideStore 精准识别。

## [v4.1.0] - 2026-12-03

- **四家独立角色工作室级语音包**：248 条经雀馆声学混音的 MP3 语音（东家爽朗女声、南家霸气男声、西家俏皮女生、北家沉稳大叔），彻底取代机械系统 TTS。
- **吃 / 碰 / 杠 / 胡三层立体物理音效**：升级骨瓷拍桌回弹、竹板、中国堂鼓、战鼓、大铜锣、古筝扫弦与金币雨，加入 BGM 自动闪避，预留真人录音一键替换目录。

## [v4.0.0] - 2026-12-03

- **100% 纯原生 Flutter ARM64 重构**：彻底移除 Capacitor 与网页套壳，支持 43 张矢量 3D 骨瓷麻将牌、「飛」万能牌精确 DP 胡牌与飞牌吃碰、开局四飞天胡及 iOS / Android / Web 跨端实时联机。
