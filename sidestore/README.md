# 打麻将 · SideStore / AltStore 官方自动更新源

本目录由 GitHub Actions ([`build-mobile.yml`](../.github/workflows/build-mobile.yml)) 自动维护并发布到 GitHub Pages：

- **软件源 JSON（SideStore / AltStore Source URL）**：  
  `https://qingtian6325-lang.github.io/mahjong/sidestore/apps.json`
- **一键添加引导页**：  
  `https://qingtian6325-lang.github.io/mahjong/sidestore/`
- **Raw 备用源地址**：  
  `https://raw.githubusercontent.com/qingtian6325-lang/mahjong/main/sidestore/apps.json`
- **Bundle Identifier**：`com.qingtian.mahjong`

每次推送新版本到 `main`，CI 会自动：
1. 在 `macos-15` 编译最新原生 ARM64 IPA（并写入与 `apps.json` 严格对齐的 `CFBundleVersion`）。
2. 上传 IPA 到 GitHub Releases。
3. 运行 `node scripts/update-sidestore-source.mjs` 自动写入最新版本号、精确字节大小、发布时间与更新日志到 `sidestore/apps.json` 并推送更新，SideStore 即可自动收到升级通知并一键无损更新！
