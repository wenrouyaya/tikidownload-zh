# 构建说明（TikiDownload 全量简体中文源码）

源码已按 `zh.json` 全量汉化：431 处字符串字面量（含 `Descargas`、`Transferencias`、`Azul/Morado/Verde/Rosa`、`APARIENCIA` 这些二进制改不动的标签），并附带 `.github/workflows/build-unsigned.yml`。

## 方式 A：GitHub Actions（不需要 Mac）

1. 新建一个仓库（私有/公开都行），把这个目录整体推上去：
   ```bash
   git init && git add . && git commit -m "zh-Hans build"
   git remote add origin https://github.com/<你的账号>/<仓库名>.git
   git push -u origin main
   ```
2. 仓库 → Actions → 左边的 `build-unsigned-ipa` → Run workflow。
3. 等 20–40 分钟（首次要现场编译 boost / openssl / libarchive / libtorrent），
   在运行页底部 `Artifacts` 下载 `TikiDownload-unsigned-ipa.zip`，里面就是
   `TikiDownload_unsigned.ipa`。
4. 用 Sideloadly / ESign / AltStore 签名安装。

## 方式 B：本机 Mac

```bash
brew install cmake        # 还需要 Xcode（App Store 装）
bash build_tikidownload.sh
# 产物：build-output/TikiDownload_unsigned.ipa
```

## 已知点

- 首次构建会现场编译 4 个静态库，约 20–40 分钟，之后有缓存会快很多。
- 产物是**未签名** IPA，装之前必须自签。
- 这份源码编出来的界面和你手机上那个一致（有 `SMART TURBO`、`VELOCIDAD TOTAL`、存储卡那套），
  比 GitHub release 那个 2.5.7 包新。
- 汉化只改字符串字面量，未改任何逻辑；`kind=="分卷ZIP"` 这类既当显示文本又当逻辑值的字符串已两边同时替换，行为不变。
