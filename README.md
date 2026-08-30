# shooosend

基于 **LocalSend 1.18.2**（Flutter 跨平台架构）改造的安卓局域网文件传输应用。
界面参考微信、理念参考 Flix：**让传文件像聊天一样**。

- 项目根：本目录（LocalSend monorepo：`app/` 为 Flutter 应用，`packages/` 为共享库与 Rust 原生 isolate）
- 已编译产物：`shooosend-release.apk`（已签名，可直接安装）

## 核心功能

| 需求 | 实现 |
| --- | --- |
| 本地设备互传文件，未来跨 iOS / Windows | 完整保留 LocalSend 跨平台架构（Flutter + Rust isolates + mTLS），传输、发现、信任逻辑与上游一致 |
| 界面参考微信、理念参考 Flix | 新增「聊天」首页 Tab（`app/lib/pages/chat/`），消息气泡式展示文件/文字/图片，像聊天一样收发 |
| 搜索 | 首页搜索框 → 全局搜索（`global_search_page.dart`），支持按聊天标题与消息内容/文件名检索 |
| 按日期查找 | 聊天页右上角「⋮」→「按日期查找聊天记录」（`date_search_page.dart`），微信式日历，有记录的日期用绿点标记，点选日期列出当日消息 |
| 网页版（手机临时服务器） | 常驻首页聊天栏顶部（`chat_list_page.dart`），开启后手机作为 HTTP 服务器，同网段浏览器通过 URL / 二维码 / 网页聊天气泡收发 |
| 信任设备 | 聊天页右上角「⋮」→「信任该设备 / 取消信任设备」，写入 favoritesProvider，首页信任标记 verified 图标 |
| 自动发现设备 | 使用 LocalSend 原生局域网发现，首页实时列出附近在线设备 |
| 安卓分享菜单 | Android 应用名设为 **shooo**，系统分享菜单出现「shooo」，选择后进入「分享至」页 |
| 「分享至」 | 任意聊天消息长按 → 转发；顶部常驻「网页版」——无设备连接时灰显，点击 Toast「网页版无设备连接」；设备离线同样灰显 |

## 界面结构

```
首页「聊天」Tab
├── 搜索框
├── 网页版（置顶常驻）
├── 有聊天记录的设备 / 信任设备
└── 附近在线设备（自动发现）

聊天页（某台设备）
├── 输入栏：文件 + 图片 + 文本 + 发送
├── 气泡内联：发送/接收、文本/文件/图片
├── 长按消息 → 转发（分享至）/ 复制 / 删除
└── 右上角「⋮」→ 按日期查找 / 信任设备 / 设备信息 / 清空聊天记录

「分享至」页（ForwardBottomSheet / ShareToSheet）
├── 网页版（置顶常驻，无连接灰显 + Toast）
├── 有历史的聊天
└── 附近设备
```

## 代码位置

- 聊天数据模型：`app/lib/model/persistence/chat_message.dart`
- 聊天历史 Provider（持久化到 SharedPreferences）：`app/lib/provider/chat_history_provider.dart`
- 网页版设备 Provider：`app/lib/provider/web_version_provider.dart`
- 聊天首页 / 聊天页 / 日历查找 / 全局搜索 / 网页版页 / 分享至：
  `app/lib/pages/chat/*.dart`、`app/lib/widget/chat/chat_bubble.dart`
- 收发钩子：`app/lib/provider/network/send_provider.dart`（发送状态回调）、
  `app/lib/provider/network/server/controller/receive_controller.dart`（接收消息/文件入库）、
  `send_controller.dart`（网页版设备记录）
- 分享入口：`app/lib/config/init.dart`（分享意图 → 打开「分享至」）、
  `app/android/app/src/main/AndroidManifest.xml`（SEND / SEND_MULTIPLE + 应用名 shooo）

## 构建（Windows / 安卓 APK）

前置：Flutter 3.44+、Android SDK（本机 `D:\Code\Android\SDK`）、JDK 17、Git。

```powershell
cd app
flutter pub get
# 首次构建 Rust 原生库需要本机 C 链接器：
#   - 推荐：Visual Studio Build Tools（MSVC）
#   - 本机方案：MinGW-w64（gcc） + rustup GNU 宿主工具链（见下）
flutter build apk --release   # 产出 app/build/app/outputs/flutter-apk/app-release.apk
```

> 说明：本机未安装 MSVC，Rust 宿主工具链采用 `1.97.1-x86_64-pc-windows-gnu` + 便携 MinGW-w64（`C:\Users\27515\mingw64`）。
> 构建时需将 `C:\Users\27515\mingw64\bin` 加入 PATH，并保持 rustup 默认宿主为 `x86_64-pc-windows-gnu`
> （`rustup set default-host x86_64-pc-windows-gnu`）。Android 交叉目标
> `aarch64-linux-android / armv7-linux-androideabi / x86_64-linux-android` 已通过 rustup 安装。

### 签名

已生成自签名密钥库（开发用）：
- `app/android/shooosend.jks`（口令见 `app/android/key.properties`，请勿公开；发布到商店请更换正式密钥）
- 若需更换：用 `keytool -genkeypair` 重新生成并更新 `key.properties`。

## 跨平台说明

- 保持 LocalSend 原版目录结构与插件依赖，`app/pubspec.yaml` 的 Dart 包名仍为 `localsend_app`
  （改动包名会破坏大量导入与 Rust 绑定，故保留内部名；Android 应用显示名已改为 shooo）。
- Rust 原生 isolate 与局域网协议、mTLS 加密、发现机制均为跨平台实现，后续可在此基础上
  直接适配 iOS / Windows / macOS / Linux 等平台。

## 环境备注

- Gradle 8.13 发行版缓存：`C:\Users\27515\.gradle\wrapper\dists\gradle-8.13-all\54h0s9kvb6g2sinako7ub77ku\`
- Rust / Cargo：`C:\Users\27515\.cargo\bin`（镜像 `rsproxy.cn`）
- 该 APK 为 debug 级联调产物之外的正式 release 构建（Rust 原生库已含 3 个 ABI）。
