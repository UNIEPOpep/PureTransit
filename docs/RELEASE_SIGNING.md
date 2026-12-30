# 问津净途 · Android Release 正式签名超详细教程

> 适用对象：本项目维护者本人（在 Windows 上为本仓库 `app/` 生成并保管正式签名 keystore，并打出正式签名的 release APK）。
> 前置阅读：[AGENTS.md](../AGENTS.md) §7.4（签名纪律）与 [docs/RELEASE.md](RELEASE.md) §2（硬门禁）。

---

## 0. 开始之前必须知道的 6 件事（避免踩不可挽回的坑）

1. **正式签名证书由你本人持有，AI 不代建、不碰密码、不进聊天、不进截图、不进仓库。** `.gitignore` 已忽略 `*.jks`、`*.keystore`、`key.properties`。
2. **丢 keystore = 永远无法给老用户发覆盖升级。** Android 靠签名证书判断「是不是同一个作者的包」。个人项目自己保管证书，没有官方商店「找回上传密钥」以外的兜底。生成后**立刻离线备份两份**（U 盘 / 移动硬盘各一份）并把密码记入密码管理器。
3. **先确认手机上现有安装包的签名。** 维护者真机在 2026-12-26 16:21 安装的 `com.puretransit.app` 是用 debug.keystore 重签的 release 测试包。后续换签见下文。
4. **MVP 0.1.0（`0.1.0+1`）采用正式签名，后续版本须沿用同一本证书。** 从调试签名切换到正式签名时，Android 会报 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`。不要直接卸载：本项目已设置 `android:allowBackup="false"`，卸载后**手机上的收藏、对比顺序、主题与深色地图设置会被永久清空且无法云恢复**。测试机换签见 §6.1；同证书升级见 §6.2。
5. **本机实测路径速查**（2026-12-26 实测存在）：
   - JDK 21（Android 自带 OpenJDK）keytool：`C:\Program Files\Android\openjdk\jdk-21.0.8\bin\keytool.exe`
   - 系统 JDK keytool：`C:\Program Files\Java\jdk-27.0.1.0.3\bin\keytool.exe`（`keytool` 已在 PATH）
   - SDK 位置：`C:\AndroidSDK`
   - `apksigner` 路径：`C:\AndroidSDK\build-tools\36.0.0\apksigner.bat`（36.0.0 与 37.0.0 均可）
   - 若你单独安装过 Android Studio，其内置 keytool 通常在 `<Android Studio安装目录>\jbr\bin\keytool.exe`，界面菜单名两种环境通用。

---

## 1. 方法一：在终端（PowerShell）创建 release 签名 keystore

### 1.1 在【仓库之外】建立存放目录

**为什么必须放仓库外**：双保险，哪怕以后改了 `.gitignore`、换工具做全量打包，私钥文件也不会被收进项目目录。

```powershell
# 在 PowerShell 中执行；把路径换成你想存的盘符，这里示例放在用户目录下的 keystores 文件夹
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\keystores" | Out-Null

# 确认该目录里现在没有同名旧文件（避免重名时 confusion）
Test-Path "$env:USERPROFILE\keystores\puretransit-release.jks"
```

预期输出：`False`。如果输出 `True`，说明文件已存在——**不要删、不要覆盖**！请先 `-list` 检查它是不是你以前生成过的证书（见 §3 常见坑）。

### 1.2 执行 keytool 生成 keystore（密码交互输入，不落历史记录）

> **为什么不把密码写在命令行里**：如果用 `-storepass 123456` 这种写法，明文密码会留在 PowerShell 历史文件和 AI/终端日志里。省略 `-storepass` 与 `-keypass` 参数时，`keytool` 会显示 `输入密钥库口令:` 并关闭回显让你盲输。

```powershell
& keytool "-J-Duser.language=en" -genkeypair -v `
  -keystore "$env:USERPROFILE\keystores\puretransit-release.jks" `
  -keyalg RSA -keysize 4096 -validity 10000 `
  -alias puretransit `
  -storetype PKCS12
```

参数解释（对照检查用）：
- `-keystore`：生成的 keystore 文件完整路径。`.jks` 只是约定俗成的后缀名；从 JDK 9 起 keytool 默认格式是 `PKCS12`，这里显式指定 `-storetype PKCS12` 保证格式与扩展名含义一致，Android Gradle 完全支持。
- `-keyalg RSA -keysize 4096`：4096 位 RSA 密钥，安全性远高于旧的 2048/1024 位。
- `-validity 10000`：有效期 10000 天（约 27.4 年），保证 20 多年后老 App 升级包也不会因为证书过期失效。不要设太短（如 365 天）。
- `-alias puretransit`：密钥条目别名。纯 ASCII 小写最省心，后面 `key.properties` 里要写同一个别名。

### 1.3 按提示逐项输入（超详细中文对照表）

回车执行后，屏幕会依次出现以下提示（若没加 `-J-Duser.language=en`，中文 Windows 上会是中文提示，含义一一对应）：

1. `Enter keystore password:` → **输入你的密钥库密码**（盲输不显示星号，输入完按回车）。
   - 建议：用 16 位以上强密码，**写进密码管理器**。记下它，等下 `storePassword` 还要用。
2. `Re-enter new password:` → **再输入一遍同样的密码**，回车确认。
3. `Enter key password for <puretransit>`（如果适用）→ 直接按回车让密钥密码与库密码一致，或输入另一个密码并记住。**为了少记一套密码，个人项目推荐与库密码相同（直接回车）**。
4. `What is your first and last name?` → **作者名称或昵称**（如 `PureTransit Maintainer`）。这是证书主题名 CN，只会写进证书，不要填你的手机号或身份证号。输入后回车。
5. `What is the name of your organizational unit?` → 组织部门名，个人项目可填 `Dev` 或直接回车跳过。
6. `What is the name of your organization?` → 组织/工作室名，个人项目可填 `Independent` 或直接回车跳过。
7. `What is the name of your City or Locality?` → 城市名拼音，如 `Guiyang`（不想透露可回车跳过）。
8. `What is the name of your State or Province?` → 省份拼音，如 `Guizhou`（可回车跳过）。
9. `What is the two-letter country code for this unit?` → 两位国家代码，填 `CN`（大写），回车。
10. `Is CN=..., OU=..., O=..., L=..., ST=..., C=CN correct?` → 核对屏幕打印的一行摘要，确认无误输入 `yes` 回车（如果输入 `no` 会重来一遍以上问答）。
11. 若提示 `Warning: PKCS12 keystore with key password different from store password...`：忽略即可，若你选择相同密码则不会出现该警告。

完成后你会看到 `Generating 4096-bit RSA key pair and self-signed certificate ...` 和 `[Storing ...puretransit-release.jks]`。

### 1.4 验证 keystore 能被读取、记下指纹 SHA-256

```powershell
# 执行后会提示输入库密码（盲输）；或不想盲输就用下方带 read-host 的版本自动管道输入
& keytool "-J-Duser.language=en" -list -v `
  -keystore "$env:USERPROFILE\keystores\puretransit-release.jks" `
  -alias puretransit
```

在输出里找到这两行并抄下来备用（**证书指纹是公开信息，不怕抄在本地笔记里**）：
- `Valid from: ... until: ...`（确认有效期确实是约 27 年后）
- `SHA256: AA:BB:CC:...`（证书 SHA-256 指纹）

### 1.5 立刻做离线备份（必做，不可跳过）

用文件资源管理器把 `C:\Users\<你的用户名>\keystores\puretransit-release.jks` **复制**到两个不同的离线介质（例如 U 盘 + 移动硬盘）。同时把 `storePassword`、`keyAlias=puretransit`、证书 SHA-256 指纹写进你的密码管理器备注。

---

## 2. 方法二：用 Android Studio 图形界面创建 release 签名 keystore

### 2.1 打开签名向导（不要直接点 Generate Signed Bundle / APK 构建包）

> 推荐先用向导「创建 keystore」，再用 Flutter 命令行构建 release APK。**因为本项目必须带 `--dart-define-from-file=../config/prod.json` 和 `--obfuscate --split-debug-info=...` 参数**，Android Studio 菜单里的 `Build > Generate Signed Bundle / APK` 不会自动读取 Flutter 的 dart-define-from-file，容易打出没地图 key、没开混淆的裸包。所以我们只用 Android Studio 建 keystore，正式出包统一用 `flutter build apk`。

两种打开向导的路径：

- **方式 A（推荐，最快且不依赖当前构建配置）**：直接打开 keytool 向导等价入口——
  1. 打开 Android Studio，进入 `File` → `New` 旁不需要新建工程，直接在菜单栏点 `Build`。
  2. 点击 `Generate Signed Bundle / APK...`。
  3. 在弹出窗口里选择 **`APK`** 单选钮，点 `Next`。
  4. 到了 `Key store path` 页面后：**先不要在这里输构建密码**，下一步请跳到 `2.2` 建 keystore。建好后点 `Cancel` 退出这个向导即可。

- **方式 B（中文语言包界面）**：`构建(B)` → `生成签名 Bundle / APK(G)...` → 选 `APK` → `下一步`。

### 2.2 在 New Key Store 窗口逐项填写

在 `Generate Signed Bundle or APK` 页面点击 **`Create new...`**（创建新的密钥库）按钮，弹出 **`New Key Store`** 窗口。各字段含义与推荐填法：

| 界面字段（英文 / 中文对照） | 填什么 | 注意事项 |
|---|---|---|
| **Key store path / 密钥库路径** | 点右侧文件夹图标，导航到仓库外的目录（如 `C:\Users\<用户名>\keystores\`），文件名填 `puretransit-release.jks` 后点保存 | **千万不要保存在 `C:\Users\...\Desktop\PureTransit` 项目目录里面**，防止误提交 |
| **Password / 密码** | 你的密钥库口令（16 位以上） | 这里是在普通文本框显示密码，**确保周围没人、没开着会议共享屏幕** |
| **Confirm / 确认密码** | 再输入一遍相同密码 | |
| **Key / 密钥区域** | | |
| **Alias / 别名** | `puretransit` | 小写英文，不要带空格或中文；等下写进 `key.properties` |
| **Password / 密码（别名密码）** | 与上面库密码填一样的密码（最省心） | 也可单独设一个密码，但要分别记住 |
| **Confirm / 确认密码** | 再输一遍 | |
| **Validity (years) / 有效期（年）** | **`25`** 或 **`30`**（默认 25 年即可） | 不要填默认 25 年以下的小数字；上限无硬限制，Android 推荐 ≥ 25 年 |
| **Certificate / 证书信息区域** | | |
| First and Last Name / 名字与姓氏 | 你的维护者昵称（如 `PureTransit Maintainer`） | 不要填身份证姓名/电话，证书 CN 可被任何解包者读到 |
| Organizational Unit / 组织单位 | 留空即可（选填） | |
| Organization / 组织 | 留空或 `Independent`（选填） | |
| City or Locality / 城市 | `Guiyang`（选填，不想写可留空） | |
| State or Province / 省/州 | `Guizhou`（选填） | |
| Country Code (XX) / 国家代码 | `CN` | **注意必填两位字母代码 `CN`，不填或填 China 会报错** |

填完后检查一遍 **Key store path 不在项目仓库目录下**、**Validity ≥ 25**、**Alias = puretransit**，点击 **`OK`**。

- Android Studio 此时会自动把该 keystore 路径填回外层向导的 `Key store path`，并自动填入密码和 Alias。
- **现在直接点最下方的 `Cancel`（取消）关掉外层向导**，不需要在这里继续 Build（原因见 §2.1 开头的说明：这里出包不会带 `prod.json` 的 `--dart-define-from-file` 与混淆符号拆分）。
- 关掉向导后，**立刻去资源管理器确认 `puretransit-release.jks` 已生成**，按 §1.5 做两份离线 U 盘备份，并把密码写进密码管理器。

### 2.3 顺手用 Android Studio 生成 `key.properties`（可选省事法）

如果你已经在 Android Studio 外层向导填好了 `Key store path` / `Key store password` / `Key alias` / `Key password`，在点 `Cancel` 前也可以不用管自动写配置（Android Studio 新版不会自动帮你写项目 `app/android/key.properties`）。**仍需按第 4 节手动创建 `app/android/key.properties`**。

---

## 3. 常见坑排查（提前知道省 2 小时）

| 现象 | 原因 | 正确处理 |
|---|---|---|
| `keytool error: java.io.IOException: Keystore file exists...`（或目标文件已存在） | 同名路径已经有一个 keystore 文件 | **绝不加 `-storetype` 删库重来，先 `-list -v` 看看是不是你已经生成过的证书！** 用新目录/新文件名重生成也可以，但旧文件别丢 |
| `keytool error: java.security.UnrecoverableKeyException: Cannot recover key` | 给别名设了与 `storePassword` 不同的 `keyPassword`，而 `key.properties` 里 `keyPassword` 写成了 `storePassword` | 打开 keystore 的密码管理器记录核对：两者不同时，`storePassword` 填库密码、`keyPassword` 填别名密码 |
| `keytool 错误: java.lang.Exception: 证书链包含未签名的证书` / 拼写错误 | 别名或国家代码含中文/空格 | 别名只用 `[a-z0-9]`，国家代码固定 `CN` |
| Android Studio 菜单点完后 Build 报错 `Keystore file ... not found` | `key.properties` 里 `storeFile` 用了 Windows 反斜杠 `\` 没转义，或路径拼错 | 见 §4：在 `.properties` 文件里一律用**正斜杠 `/`** 写绝对路径 |
| 手机安装时报 `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 手机上装的是 debug.keystore 签名的旧包，证书与新 release 包不一致 | **备份好需要的信息后卸载旧 `com.puretransit.app` 再安装**（见 §6 的警告，不可盲目执行） |

---

## 4. 配置 `app/android/key.properties`（让 Gradle 自动使用正式签名）

### 4.1 创建文件

在仓库内创建文件 **`app/android/key.properties`**（注意是 `app/android/` 下面，不是 `app/` 下面，也不是 `android/` 根目录下）。该文件已被 `.gitignore` 忽略（第 127 行左右 `key.properties` 与 `app/android/key.properties` 两条规则同时覆盖），不会进 Git。

### 4.2 内容与路径规则

用 UTF-8 编码保存以下内容（记事本默认 Windows-10/11 存为 UTF-8 不带 BOM 即可；若带 BOM Gradle `Properties` 也能容忍第一行键名异常的情况，但**最稳妥是用 VS Code 右下角确认编码为 `UTF-8` 无 BOM**）：

```properties
storeFile=C:/Users/你的Windows用户名/keystores/puretransit-release.jks
storePassword=这里填你刚才设置的密钥库密码
keyAlias=puretransit
keyPassword=这里填密钥的密码（若与库密码相同就填同一个）
```

**四个必须遵守的细节**：
1. **路径分隔符用正斜杠 `/`**，不要写 `C:\Users\...`。Gradle `Properties` 会把 `\U` 当非法转义或路径解析失败。
2. **`storeFile` 解析基准**：看 `app/android/app/build.gradle.kts:47` —— `storeFile = rootProject.file(requiredValue("storeFile"))`，`rootProject` 是 `app/android/`，所以**相对路径相对于 `app/android/` 解析**。个人签名强烈建议像上面一样写**绝对路径**，避免相对层级写错。
3. **等号两边不要加引号**：`.properties` 不是 YAML/JSON，`storePassword=abc` 的值就是 `abc`，写成 `"abc"` 会把引号也算进密码导致验证失败！
4. **检查行尾与空格**：`storePassword=你的密码` 后面不要有多余空格。

### 4.3 验证 Gradle 认到了正式签名配置

在 `app/` 目录下用 Flutter 官方命令打 release 包（**这一步不会安装到手机**）：

```powershell
cd app

# 首次发布建议建一份 config/prod.json（从 config/dev.example.json 复制，填入真实天地图 key）
# Copy-Item ..\config\dev.example.json ..\config\prod.json  # 若 prod.json 已存在不要覆盖！
# 然后用编辑器在 prod.json 里填入正式 TIANDITU_KEY；PACK_MANIFEST_URL 若暂不上传离线包可留空 ""。

flutter build apk --release --target-platform android-arm64 --dart-define-from-file=../config/prod.json --obfuscate --split-debug-info=../.dsh-tmp/flutter-symbols/0.1.1-arm64
```

> **混淆符号必须备份**：`../.dsh-tmp/flutter-symbols/<版本>/` 下的 `app.android-arm64.symbols` 是以后把混淆崩溃堆栈还原回 Dart 类名方法名的唯一钥匙。**私密保存、绝不放进公开 APK 分发目录或对象存储公共目录。**

### 4.4 用 `apksigner` 验证真的签了名、且不是 debug 证书

> 默认配置为 `app/android/key.properties`。隔离构建时可在本次进程用 `PURETRANSIT_SIGNING_PROPERTIES` 指定已有外部配置的绝对路径；密钥库相对路径以配置文件所在目录为准。指定的外部文件不存在会停止构建。两种配置都没提供时产生未签名包，必须运行下方命令核对成品。

```powershell
# 在 app/ 目录执行
& "C:\AndroidSDK\build-tools\36.0.0\apksigner.bat" verify --print-certs build\app\outputs\flutter-apk\app-release.apk
```

**预期输出特征（三条全满足才算正式签名就绪）**：
1. 命令退出码为 0，没有报 `DOES NOT VERIFY` 或 `Missing META-INF/MANIFEST.MF`。
2. 打印出 `Signer #1 certificate DN: CN=...`（就是你刚填的作者昵称），以及 `Signer #1 certificate SHA-256 digest: ...`（一串无冒号小写十六进制）。
3. **核对**：把这里的 SHA-256 digest 去掉冒号转小写，必须与 §1.4 你在 keystore 里看到的 `SHA256` 完全一致；且 **DN 绝不能包含 `CN=Android Debug`**。

**再验 16 KB 页对齐**（Android 15+ / 部分新设备要求）：

```powershell
& "C:\AndroidSDK\build-tools\36.0.0\zipalign.exe" -c -P 16 -v 4 build\app\outputs\flutter-apk\app-release.apk
```

末尾输出 `Verification successful` 即通过（2026-12-26 在 `C:\AndroidSDK\build-tools\36.0.0\zipalign.exe` 实测输出拼写正常的 `successful`；旧教程误记为少一个 c 已订正）。另外，本机 JDK 27 下运行 `apksigner.bat` 会打印 `java.lang.System::loadLibrary` 的 restricted method 告警（前面带 `WARNING:`），属 Java 模块系统提示，不影响验签结果。

---

## 5. 递增版本号 `version` 的 `+n`（即 `versionCode`，覆盖升级必备）

Android 允许同证书高版本覆盖低版本，靠的是 `versionCode`（`+n` 里的 `n`），不是版本名字符串。

修改 `app/pubspec.yaml` 第 4 行：

```yaml
version: 0.1.0+1
```

每次对外发版必须把 `+n` 递增（例如当前已是 `0.1.0+1`，下一次改为 `0.1.0+2`，再往后 `0.1.0+3`……）。改完跑 `flutter pub get` 或直接跑 `flutter build apk`（构建时会同步 `.dart_tool/package_config.json` 版本信息）。

---

## 6. 真机安装与覆盖升级验证（非常重要，严格按顺序）

### 6.1 正式签名第一次装到设备：若设备上仍是 debug 重签包，必须先卸载

> **2026-12-26 状态更新**：维护者本机（HONOR BRQ-AN00）上的 `com.puretransit.app` **已在维护者明确同意清空收藏/偏好后卸载旧 debug 重签包，并换为正式签名版（证书 SHA-256 `238afbe19cc20f1837867a1d71a14972f8b20925d5ebb8e41ac30a42641d5154`）**。此后在这台机器上做 `0.1.0+2` 及以后覆盖升级可**直接 `install -r`，无需卸载**。
> 下面 6.1 的卸载步骤仅适用于**尚未换成正式签名**的其它设备（如重装过 debug 包的测试机）。

当前部分测试设备上的 `com.puretransit.app` 可能是用 **debug.keystore** 签的，Android 不允许换证书覆盖安装。

> ⚠️ **卸载警告（读清楚再执行）**：因为 `android:allowBackup="false"`，卸载 `com.puretransit.app` 会**永久删除该应用在本机上的所有收藏、对比记录与设置**。请确认你能接受（或先在另一台测试机/模拟器上做本测试），不要顺手卸载 `com.guiyangbus.guiyang_transit`（那是旧包名的另一个应用，别动它）。

确认后执行：

```powershell
# 卸载当前包名的 debug 重签版本（仅 com.puretransit.app）
adb -s DEVICE_SERIAL uninstall com.puretransit.app

# 安装正式签名的 release 包
adb -s DEVICE_SERIAL install app\build\app\outputs\flutter-apk\app-release.apk

# 启动并检查进程起来、没有闪退
adb -s DEVICE_SERIAL shell am start -W -n com.puretransit.app/.MainActivity
```

### 6.2 验证「正式签名能覆盖升级且保留收藏」

以 MVP 0.1.0 为升级起点，验证同证书签名的后续构建能直接覆盖 `0.1.0+1`，且用户收藏不丢。下面以 `0.1.1`（内部版本码 `2`）为例：

1. 在刚才已安装正式签名包的设备上，手动收藏 1–2 个站点或线路（例如 248 路某个站）。
2. 按[版本和构建约定](RELEASE.md#应用版本与更新清单)核对版本名及独立版本码，再按 §4.3 打 ARM64 包（沿用已配置的发布证书，重打时使用新的符号目录）。
3. **不要卸载手机上的应用**，直接覆盖安装：

   ```powershell
   adb -s DEVICE_SERIAL install -r build\app\outputs\flutter-apk\app-release.apk
   adb -s DEVICE_SERIAL shell am start -W -n com.puretransit.app/.MainActivity
   ```

4. 检查：命令返回 `Success`，打开 App 后首页与「收藏」标签里刚才收藏的条目**原样还在**。这证明正式签名覆盖升级链路完全打通。

---

## 7. 把 keystore 和符号文件备份好

每次发版结束后确认这三样东西在离线备份盘里各有一份最新副本：
1. `puretransit-release.jks`（正式签名密钥库文件本身）
2. `storePassword` / `keyPassword` / `keyAlias`（记在你的密码管理器里）
3. 对应版本号的 `app.android-arm64.symbols`（混淆符号表，每个版本单独建文件夹，如 `0.1.0+1`、`0.1.0+2`，互不覆盖）
