/* Raina 全离线中文自然语言解析与热量估算引擎（100% 本地运行） */
window.RainaNLU = (() => {
  const FOOD_CALORIES = [
    ["无糖豆浆", 65], ["脱脂牛奶", 90], ["全麦面包", 130], ["半碗米饭", 115], ["红烧牛肉面", 550],
    ["水煮蛋", 75], ["荷包蛋", 120], ["茶叶蛋", 80], ["鸡胸肉", 165], ["杂粮饭", 200],
    ["小米粥", 110], ["三明治", 320], ["牛肉面", 520], ["三文鱼", 260], ["西兰花", 55],
    ["牛油果", 160], ["黑咖啡", 10], ["无糖茶", 0], ["蛋炒饭", 450], ["煎饼果子", 420],
    ["酸辣粉", 390], ["麻辣烫", 480], ["轻食碗", 360], ["煎蛋", 120], ["鸡蛋", 78],
    ["豆浆", 110], ["牛奶", 150], ["酸奶", 140], ["燕麦", 180], ["吐司", 140],
    ["面包", 220], ["包子", 210], ["馒头", 220], ["饺子", 360], ["馄饨", 320],
    ["米饭", 230], ["面条", 350], ["拌面", 480], ["红薯", 160], ["玉米", 140],
    ["汉堡", 550], ["披萨", 600], ["牛排", 380], ["牛肉", 250], ["排骨", 360],
    ["炸鸡", 480], ["鸡腿", 280], ["沙拉", 180], ["蔬菜", 70], ["青菜", 60],
    ["豆腐", 110], ["苹果", 85], ["香蕉", 105], ["蓝莓", 60], ["草莓", 50],
    ["美式", 15], ["拿铁", 160], ["奶茶", 380], ["可乐", 140], ["坚果", 170],
    ["蛋糕", 350], ["饼干", 200], ["粥", 120], ["鱼", 200], ["虾", 130]
  ].sort((a, b) => b[0].length - a[0].length);

  function parseChineseNumber(str) {
    if (!str) return null;
    if (/^\d+$/.test(str)) return parseInt(str, 10);
    const map = { 零: 0, 一: 1, 二: 2, 两: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9, 十: 10 };
    if (str.length === 1 && map[str] !== undefined) return map[str];
    if (str.startsWith("十")) {
      if (str.length === 1) return 10;
      const u = parseChineseNumber(str.slice(1));
      return u !== null ? 10 + u : null;
    }
    if (str.includes("十")) {
      const [a, b] = str.split("十");
      const tens = map[a] ?? 1;
      const unit = b ? (parseChineseNumber(b) ?? 0) : 0;
      return tens * 10 + unit;
    }
    return null;
  }

  function startOfDay(date) {
    const d = new Date(date);
    d.setHours(0, 0, 0, 0);
    return d;
  }

  function addDays(date, days) {
    const d = new Date(date);
    d.setDate(d.getDate() + days);
    return d;
  }

  function parseDateTime(text, referenceDate = new Date(), inheritedDay = null) {
    const matched = [];
    let targetDay = inheritedDay ? startOfDay(inheritedDay) : startOfDay(referenceDate);
    let hasExplicitDay = false;

    // 0. 相对延迟时间：如“10分钟后”、“五分钟之后”、“半小时以后”、“过5分钟”
    const relAfterMatch = text.match(/(?:过\s*)?(半个?小时|[0-9一二两三四五六七八九十]{1,3}\s*(?:分钟|分|个?小时|天))\s*(?:之?后|以后)?/);
    if (relAfterMatch && (text.includes("后") || text.includes("过"))) {
      const ms = parseDurationMs(relAfterMatch[1]);
      if (ms) {
        return {
          date: new Date(referenceDate.getTime() + ms),
          hasExplicitDay: true,
          hasExplicitTime: true,
          isRelativeCountdown: true,
          matched: [relAfterMatch[0]]
        };
      }
    }

    const dayMap = [
      ["大后天", 3], ["后天", 2], ["明天", 1], ["明日", 1],
      ["今天", 0], ["今日", 0], ["今晚", 0]
    ];
    for (const [kw, offset] of dayMap) {
      if (text.includes(kw)) {
        targetDay = addDays(startOfDay(referenceDate), offset);
        hasExplicitDay = true;
        matched.push(kw);
        break;
      }
    }

    if (!hasExplicitDay) {
      const wdMatch = text.match(/(下周|本周|这周|星期|周)([一二三四五六日天])/);
      if (wdMatch) {
        const prefix = wdMatch[1];
        const ch = wdMatch[2];
        const wdTable = { 日: 0, 天: 0, 一: 1, 二: 2, 三: 3, 四: 4, 五: 5, 六: 6 };
        const targetWd = wdTable[ch];
        const curWd = referenceDate.getDay();
        let delta = targetWd - curWd;
        if (prefix === "下周") delta += 7;
        else if (delta < 0 && prefix !== "本周" && prefix !== "这周") delta += 7;
        targetDay = addDays(startOfDay(referenceDate), delta);
        hasExplicitDay = true;
        matched.push(wdMatch[0]);
      }
    }

    let hour = null;
    let minute = 0;
    let hasExplicitTime = false;

    const colonMatch = text.match(/(\d{1,2})[:：](\d{1,2})/);
    if (colonMatch) {
      const h = parseInt(colonMatch[1], 10);
      const m = parseInt(colonMatch[2], 10);
      if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        hour = h;
        minute = m;
        hasExplicitTime = true;
        matched.push(colonMatch[0]);
      }
    } else {
      const cnMatch = text.match(/(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|今晚)?\s*([0-9一二两三四五六七八九十]{1,3})\s*[点时](半|一刻|三刻|[0-9一二三四五六七八九十]{1,2}分?)?/);
      if (cnMatch) {
        const period = cnMatch[1] || "";
        let h = parseChineseNumber(cnMatch[2]);
        const minStr = cnMatch[3] || "";
        if (h !== null) {
          if (["下午", "傍晚", "晚上", "今晚"].includes(period) && h < 12) h += 12;
          else if (period === "中午" && h < 11) h += 12;
          else if (period === "凌晨" && h === 12) h = 0;
          if (h >= 0 && h <= 23) {
            hour = h;
            if (minStr === "半") minute = 30;
            else if (minStr === "一刻") minute = 15;
            else if (minStr === "三刻") minute = 45;
            else if (minStr) minute = parseChineseNumber(minStr.replace("分", "")) ?? 0;
            hasExplicitTime = true;
            matched.push(cnMatch[0]);
          }
        }
      } else {
        // 仅说了模糊时段（如“下午健身”、“晚上看书”、“待会儿开会”）
        const fuzzyPeriods = [
          ["凌晨", 1, 0], ["早上", 8, 30], ["早晨", 8, 30], ["上午", 9, 30],
          ["中午", 12, 0], ["下午", 15, 0], ["傍晚", 18, 0], ["晚上", 20, 0], ["今晚", 20, 0]
        ];
        for (const [kw, fh, fm] of fuzzyPeriods) {
          if (text.includes(kw)) {
            hour = fh;
            minute = fm;
            hasExplicitTime = true;
            matched.push(kw);
            break;
          }
        }
      }
    }

    if (!hasExplicitDay && !hasExplicitTime) return null;

    const result = new Date(targetDay);
    result.setHours(hour !== null ? hour : 9, minute, 0, 0);
    return { date: result, hasExplicitDay, hasExplicitTime, matched };
  }

  function parseDurationMs(text) {
    if (text.includes("半小时") || text.includes("半个小时")) return 30 * 60 * 1000;
    const mMatch = text.match(/([0-9一二两三四五六七八九十]{1,3})\s*(分钟|分)/);
    if (mMatch) {
      const n = parseChineseNumber(mMatch[1]);
      if (n !== null) return n * 60 * 1000;
    }
    const hMatch = text.match(/([0-9一二两三四五六七八九十]{1,2})\s*(个?小时)/);
    if (hMatch) {
      const n = parseChineseNumber(hMatch[1]);
      if (n !== null) return n * 3600 * 1000;
    }
    const dMatch = text.match(/([0-9一二两三四五六七八九十]{1,2})\s*天/);
    if (dMatch) {
      const n = parseChineseNumber(dMatch[1]);
      if (n !== null) return n * 86400 * 1000;
    }
    return null;
  }

  function parseRecurrence(text) {
    if (text.includes("每个工作日") || text.includes("工作日重复") || text.includes("工作日")) return "weekdays";
    if (text.includes("每个周末") || text.includes("周末重复")) return "weekends";
    if (text.includes("每天") || text.includes("每日")) return "daily";
    if (text.includes("每周")) return "weekly";
    if (text.includes("每月")) return "monthly";
    return "none";
  }

  function cleanTitle(raw, matchedTimes) {
    let t = raw;
    for (const m of matchedTimes) t = t.replace(m, "");
    const fillers = [
      "帮我", "请", "提醒我", "安排", "新建日程", "添加日程", "记录", "我要", "去",
      "每天", "每日", "每个工作日", "每个周末", "每周", "每月", "然后", "接着", "另外", "还有", "再"
    ];
    for (const f of fillers) t = t.split(f).join("");
    t = t.replace(/^[\s，,。；;、：:]+|[\s，,。；;、：:]+$/g, "");
    return t || "待办日程";
  }

  function splitAndParseSchedules(text, referenceDate = new Date(), defaultDurationMinutes = 30) {
    // 保护“五分钟之后/半小时以后”不被“之后”误切分
    const protectedText = text
      .replace(/(分钟|分|小时|天)\s*(之后|以后)/g, "$1后")
      .replace(/(半个?小时)\s*(之后|以后)/g, "$1后");
    const normalized = protectedText.replace(/(再然后|然后|接着|另外|还有|[；;。\n，,])/g, "|");
    const segments = normalized.split("|").map(s => s.trim()).filter(Boolean);
    const items = [];
    let inheritedDay = null;

    for (const seg of segments) {
      const parsed = parseDateTime(seg, referenceDate, inheritedDay);
      if (!parsed) continue;
      if (parsed.hasExplicitDay) inheritedDay = startOfDay(parsed.date);
      const startDate = parsed.date;
      const endDate = new Date(startDate.getTime() + defaultDurationMinutes * 60 * 1000);
      items.push({
        id: crypto.randomUUID ? crypto.randomUUID() : ("sch-" + Date.now() + "-" + Math.random().toString(16).slice(2)),
        title: cleanTitle(seg, parsed.matched),
        startISO: startDate.toISOString(),
        endISO: endDate.toISOString(),
        recurrence: parseRecurrence(seg),
        notes: "",
        completed: false,
        reminderModeOverride: null,
        leadMinutesOverride: parsed.isRelativeCountdown ? 0 : null,
        soundOverride: null,
        allowOverlapConfirmed: false
      });
    }
    return items;
  }

  function estimateCalories(desc) {
    let remaining = desc;
    let total = 0;
    for (const [kw, cal] of FOOD_CALORIES) {
      const idx = remaining.indexOf(kw);
      if (idx !== -1) {
        const prefix = remaining.slice(Math.max(0, idx - 4), idx);
        let mult = 1;
        if (prefix.includes("半")) mult = 0.5;
        else if (prefix.includes("两") || prefix.includes("2")) mult = 2;
        else if (prefix.includes("三") || prefix.includes("3")) mult = 3;
        else if (prefix.includes("四") || prefix.includes("4")) mult = 4;
        total += Math.round(cal * mult);
        remaining = remaining.slice(0, idx) + remaining.slice(idx + kw.length);
      }
    }
    return total > 0 ? total : 250;
  }

  function parseSettingUpdate(text, referenceDate) {
    const firstInt = () => {
      const m = text.match(/\d+/);
      return m ? parseInt(m[0], 10) : null;
    };

    if (text.includes("提醒方式") || text.includes("苹果日历") || text.includes("闹钟提醒") || text.includes("弹窗通知")) {
      if (text.includes("苹果日历") || text.includes("日历")) return { key: "defaultReminderMode", value: "apple_calendar", label: "默认提醒方式已切换为：苹果日历通知" };
      if (text.includes("闹钟") || text.includes("计时器")) return { key: "defaultReminderMode", value: "alarm_timer", label: "默认提醒方式已切换为：闹钟/计时器提醒" };
      if (text.includes("弹窗") || text.includes("通知")) return { key: "defaultReminderMode", value: "app_notification", label: "默认提醒方式已切换为：App 弹窗通知" };
    }

    if (text.includes("静音") && text.includes("震动")) {
      const val = !(text.includes("关闭") || text.includes("取消"));
      return { key: "autoVibrateWhenSilent", value: val, label: val ? "已开启静音时自动震动" : "已关闭静音时自动震动" };
    }

    if (text.includes("提示音") || text.includes("音效")) {
      if (text.includes("关闭") || text.includes("关掉")) return { key: "soundEnabled", value: false, label: "已关闭提醒音效" };
      if (text.includes("开启") || text.includes("打开")) return { key: "soundEnabled", value: true, label: "已开启提醒音效" };
      if (text.includes("风铃")) return { key: "selectedSound", value: "gentle_bell", label: "已切换提示音为：柔和风铃" };
      if (text.includes("木琴")) return { key: "selectedSound", value: "crisp_marimba", label: "已切换提示音为：轻快木琴" };
      if (text.includes("鸟")) return { key: "selectedSound", value: "morning_bird", label: "已切换提示音为：晨间鸟鸣" };
      if (text.includes("静音")) return { key: "selectedSound", value: "muted", label: "已切换提示音为：静音（仅震动）" };
      if (text.includes("默认") || text.includes("清脆")) return { key: "selectedSound", value: "default_chime", label: "已切换提示音为：默认清脆提示" };
    }

    if (text.includes("提前") && (text.includes("分钟") || text.includes("分"))) {
      const mins = firstInt();
      if (mins !== null) {
        if (text.includes("周末")) return { key: "weekendLeadMinutes", value: mins, label: `周末默认提前提醒已设为 ${mins} 分钟` };
        if (text.includes("工作日")) return { key: "weekdayLeadMinutes", value: mins, label: `工作日默认提前提醒已设为 ${mins} 分钟` };
      }
    }

    const isEnable = text.includes("开启") || text.includes("打开");
    const isDisable = text.includes("关闭") || text.includes("关掉") || text.includes("取消");
    if (isEnable || isDisable) {
      const flag = isEnable && !isDisable;
      if (text.includes("多余推送") || text.includes("多余消息")) return { key: "enableExtraProactive", value: flag, label: `已${flag ? "开启" : "关闭"}多余主动推送` };
      if (text.includes("日报") || text.includes("23点") || text.includes("睡觉提醒")) return { key: "enableDailyReport23PM", value: flag, label: `已${flag ? "开启" : "关闭"}每日23点日报与睡觉提醒` };
      if (text.includes("起床") && text.includes("询问")) return { key: "enableWakeupMealAsk", value: flag, label: `已${flag ? "开启" : "关闭"}起床后用餐询问` };
      if (text.includes("早餐") || text.includes("12点") || text.includes("进食提醒")) return { key: "enableNoonBreakfastAsk", value: flag, label: `已${flag ? "开启" : "关闭"}中午12点早餐询问` };
      if (text.includes("进食窗") || text.includes("截止")) return { key: "enableEatingWindowReminder", value: flag, label: `已${flag ? "开启" : "关闭"}8小时进食窗截止提醒` };
      if (text.includes("洗澡") || text.includes("下班提醒")) return { key: "enableWorkOffShower", value: flag, label: `已${flag ? "开启" : "关闭"}下班后洗澡提醒` };
      if (text.includes("日程提醒") || text.includes("到期提醒")) return { key: "enableScheduleReminder", value: flag, label: `已${flag ? "开启" : "关闭"}日程到期提醒` };
    }

    if (text.includes("目标热量") || text.includes("基础热量") || text.includes("消耗目标")) {
      const kcal = firstInt();
      if (kcal && kcal >= 800) return { key: "dailyCalorieTarget", value: kcal, label: `每日目标热量已设为 ${kcal} 千卡` };
    }

    if (text.includes("进食窗") || text.includes("进食时间窗")) {
      const h = firstInt();
      if (h && h >= 4 && h <= 16) return { key: "eatingWindowHours", value: h, label: `进食时间窗已设为 ${h} 小时` };
    }

    if (text.includes("洗澡") && (text.includes("设为") || text.includes("改成"))) {
      const m = firstInt();
      if (m && m >= 5) return { key: "showerDelayMinutes", value: m, label: `下班后洗澡提醒间隔已设为 ${m} 分钟` };
    }

    return null;
  }

  function parseVoiceCommand(rawText, referenceDate = new Date(), defaultDurationMinutes = 30) {
    const text = (rawText || "").trim();
    if (!text) return { type: "unknown", rawText };

    // 1. 语音改设置
    const setting = parseSettingUpdate(text, referenceDate);
    if (setting) return { type: "update_setting", setting };

    // 2. 下班打卡
    if (text.includes("下班") && !text.includes("设置") && !text.includes("默认")) {
      const parsed = parseDateTime(text, referenceDate);
      return { type: "confirm_work_off", time: parsed ? parsed.date : referenceDate };
    }

    // 3. 计划用餐 / 饮食记录
    if (text.includes("计划") && (text.includes("吃") || text.includes("用餐") || text.includes("早饭") || text.includes("早餐"))) {
      const parsed = parseDateTime(text, referenceDate);
      if (parsed) return { type: "set_planned_meal", time: parsed.date, note: text };
    }
    if (["吃了", "吃过", "喝了", "早餐", "早饭", "午餐", "午饭", "中饭", "晚餐", "晚饭", "加餐", "夜宵"].some(k => text.includes(k))) {
      let mealType = "snack";
      if (text.includes("早")) mealType = "breakfast";
      else if (text.includes("午") || text.includes("中饭")) mealType = "lunch";
      else if (text.includes("晚")) mealType = "dinner";
      const parsed = parseDateTime(text, referenceDate);
      let desc = text;
      if (parsed) parsed.matched.forEach(m => { desc = desc.replace(m, ""); });
      ["我", "今天", "早餐", "早饭", "午餐", "午饭", "晚餐", "晚饭", "吃了", "喝了", "吃", "喝"].forEach(w => { desc = desc.split(w).join(""); });
      desc = desc.replace(/^[\s，,。；;、]+|[\s，,。；;、]+$/g, "") || text;
      return { type: "log_meal", mealType, foodDescription: desc, time: parsed ? parsed.date : referenceDate };
    }

    // 4. 删除 / 推迟 / 修改 / 查看日程
    if (text.startsWith("删除") || text.includes("删掉") || (text.includes("取消") && text.includes("日程"))) {
      const kw = text.replace(/(删除|删掉|取消|日程|提醒|的)/g, "").trim();
      return { type: "delete_schedule", keyword: kw };
    }
    if (/推迟|延后|顺延|延迟|晚点|晚了|往后挪|后延/.test(text)) {
      const delayMs = parseDurationMs(text);
      const newDate = delayMs ? null : (parseDateTime(text, referenceDate)?.date || null);
      const idx = text.search(/推迟|延后|顺延|延迟|晚点|晚了|往后挪|后延/);
      const kw = text.slice(0, idx).replace(/(把|将|我的|日程|提醒|给|帮我|请)/g, "").trim();
      return { type: "postpone_schedule", keyword: kw, rawText: text, delayMs, newDate };
    }
    if ((text.includes("改到") || text.includes("改成") || text.includes("修改")) && !text.includes("设置")) {
      const newDate = parseDateTime(text, referenceDate)?.date || null;
      const idx = text.search(/改到|改成|修改/);
      const kw = text.slice(0, idx).replace(/(把|将|我的|日程|提醒)/g, "").trim();
      return { type: "edit_schedule", keyword: kw, newDate };
    }
    if (text.includes("查看") || text.includes("有什么日程") || text.includes("什么安排") || text.includes("日程表")) {
      const parsed = parseDateTime(text, referenceDate);
      return { type: "view_schedules", targetDay: parsed ? parsed.date : referenceDate };
    }

    // 5. 长语音自动拆分成多条日程
    const schedules = splitAndParseSchedules(text, referenceDate, defaultDurationMinutes);
    if (schedules.length > 0) {
      return { type: "create_schedules", items: schedules };
    }

    // 6. 兜底：如果用户直接说了一件待办但没提时间（如“买牛奶”、“交水电费”），自动安排在当前时间 30 分钟后，避免语音白说
    if (text.length >= 2) {
      const fallbackStart = new Date(referenceDate.getTime() + 30 * 60 * 1000);
      const fallbackEnd = new Date(fallbackStart.getTime() + defaultDurationMinutes * 60 * 1000);
      return {
        type: "create_schedules",
        items: [{
          id: "sch-" + Date.now() + "-" + Math.random().toString(16).slice(2),
          title: cleanTitle(text, []),
          startISO: fallbackStart.toISOString(),
          endISO: fallbackEnd.toISOString(),
          recurrence: parseRecurrence(text),
          notes: "（未指定具体时间，已默认安排在30分钟后，可在日程页调整）",
          completed: false,
          reminderModeOverride: null,
          leadMinutesOverride: null,
          soundOverride: null,
          allowOverlapConfirmed: false
        }]
      };
    }

    return { type: "unknown", rawText };
  }

  return {
    parseDateTime,
    parseDurationMs,
    parseRecurrence,
    splitAndParseSchedules,
    estimateCalories,
    parseVoiceCommand
  };
})();
