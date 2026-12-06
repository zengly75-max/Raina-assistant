# Raina AI 助理（iPhone 全离线隐私版）

Raina 是一款专为 iPhone 设计的**全离线优先、隐私至上**的个人 AI 生活与日程助理，所有语音识别、自然语言理解、日程、饮食热量、下班打卡及 Apple Health 睡眠分析均在本地完成，**绝不上传任何个人数据至云端**。

---

## 核心功能清单

1. **全离线语音日程管理**
   - 语音新建、查看、编辑、推迟、删除日程，支持每天/工作日/周末/每周/每月重复日程。
   - **长语音自动拆分**：一句话说出多个安排（如“明天上午9点开会，然后下午3点见客户”），自动拆分为多条日程并继承日期上下文。
   - **时间重叠冲突检测**：检测到时间重叠时主动弹窗提醒，支持“自动调整到空闲时间”或“保留并行重叠日程”。
2. **三合一提醒方式与音效/静音适配**
   - 支持 **App 弹窗通知**、**苹果日历通知（EventKit 同步）**、**闹钟/计时器提醒** 三种方式。
   - 提示音支持开启、关闭、切换多种风格或静音；**手机处于静音状态时自动改为震动提醒**。
   - 支持分别设置**工作日**与**周末**默认提前提醒时长，并支持单条日程单独覆盖。
3. **主动消息与每日 23:00 情绪价值日报**
   - 日程到期提醒、进食询问、23:00 总结日报（附带情绪价值与晚安睡觉提醒），其余多余推送可按需关闭。
4. **苹果健康（HealthKit）睡眠读取**
   - 本地读取入睡时间、起床时间、深睡/浅睡/REM 时长，仅本地加密留存。
5. **科学进食与热量缺口管理**
   - 起床后 30 分钟内主动询问今日计划用餐时间；中午 12:00 询问早餐时间与食物。
   - 离线词典自动估算食物热量与当日热量缺口；依据 **8 小时进食时间窗**自动计算截止时间并提前提醒。
   - 支持本地查询**周总热量**与**日均热量**。
6. **下班与洗漱关怀**
   - 确认并记录下班时间，**40 分钟后自动提醒洗澡**；23:00 推送日报并提醒上床睡觉。
7. **语音修改全部设置**
   - 支持通过语音修改提醒方式、音效、工作日/周末提前时长、主动推送开关、目标热量、进食窗时长等全部设置。

---

## 没有苹果电脑（Windows）如何编译并安装到 iPhone？

本项目已内置 **XcodeGen (`project.yml`)** 与 **GitHub Actions 云端 macOS 自动编译工作流 (`.github/workflows/build-ios.yml`)**，无需本地 Mac 即可完成编译和安装：

### 第 1 步：推送到 GitHub 自动编译 `.ipa`
1. 在 GitHub 创建一个私有仓库（例如 `raina-ios-assistant`）。
2. 将 `D:\Raina AI助理` 中的所有文件提交并推送到 `main` 分支：
   ```powershell
   git init
   git add .
   git commit -m "init Raina iOS offline assistant"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/raina-ios-assistant.git
   git push -u origin main
   ```
3. 打开 GitHub 仓库的 **Actions** 页面，等待 `Build iOS IPA (No Mac Required)` 运行完成（约 3~5 分钟，会自动跑完 iOS 模拟器单元测试并生成安装包）。
4. 在该次运行页面的 **Artifacts** 中下载 `Raina-unsigned-ipa`，解压得到 `Raina-unsigned.ipa`。

### 第 2 步：在 Windows 上安装到你的 iPhone
1. 在 Windows 安装免费侧载工具 **Sideloadly**（官网 `sideloadly.io`）或 **AltStore**（配合 Windows 版 iTunes）。
2. 用数据线将 iPhone 连接到 Windows 电脑并信任设备。
3. 打开 Sideloadly，拖入 `Raina-unsigned.ipa`，输入你的 Apple ID 签名并点击 **Start** 安装。
4. 安装完成后，在 iPhone 打开 **设置 -> 通用 -> VPN与设备管理**，信任你的 Apple ID 开发者证书即可打开使用。

> 注：使用个人免费 Apple ID 侧载时，注意在 `project.yml` 中将 `PRODUCT_BUNDLE_IDENTIFIER` 改为你自己的唯一标识；Sideloadly 会自动帮你重签并注入对应描述文件。
