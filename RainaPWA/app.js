/* Raina iPhone 离线主屏幕版核心引擎（全本地存储，绝不上传云端） */
(() => {
  const STORAGE_KEY = "raina_offline_state_v1";

  const DEFAULT_SETTINGS = {
    defaultReminderMode: "apple_calendar", // 默认直接导入苹果日历（app_notification | apple_calendar | alarm_timer）
    soundEnabled: true,
    selectedSound: "default_chime", // default_chime | gentle_bell | crisp_marimba | morning_bird | muted
    autoVibrateWhenSilent: true,
    weekdayLeadMinutes: 15,
    weekendLeadMinutes: 30,
    enableScheduleReminder: true,
    enableWakeupMealAsk: true,
    enableNoonBreakfastAsk: true,
    enableEatingWindowReminder: true,
    enableWorkOffShower: true,
    enableDailyReport23PM: true,
    enableExtraProactive: false,
    dailyCalorieTarget: 2000,
    eatingWindowHours: 8,
    showerDelayMinutes: 40
  };

  const MODE_LABELS = {
    app_notification: "App 弹窗通知",
    apple_calendar: "苹果日历通知",
    alarm_timer: "闹钟/计时器提醒"
  };

  const SOUND_LABELS = {
    default_chime: "默认清脆提示",
    gentle_bell: "柔和风铃",
    crisp_marimba: "轻快木琴",
    morning_bird: "晨间鸟鸣",
    muted: "静音（仅震动）"
  };

  const RECURRENCE_LABELS = {
    none: "不重复",
    daily: "每天",
    weekdays: "每个工作日",
    weekends: "每个周末",
    weekly: "每周",
    monthly: "每月"
  };

  const MEAL_LABELS = {
    breakfast: "早餐",
    lunch: "午餐",
    dinner: "晚餐",
    snack: "加餐/饮品"
  };

  let state = loadState();
  let activeTab = "today";
  let selectedScheduleDateStr = toDateInputValue(new Date());
  let conflictQueue = [];
  let currentConflict = null;
  let editingScheduleId = null;
  let firedReminderKeys = new Set();
  let speechRecognition = null;
  let isRecognizing = false;

  // MARK: - 本地存储（100% 离线）

  function loadState() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        return {
          schedules: parsed.schedules || [],
          sleepRecords: parsed.sleepRecords || [],
          meals: parsed.meals || [],
          nutritionPlans: parsed.nutritionPlans || {},
          workOffRecords: parsed.workOffRecords || {},
          settings: { ...DEFAULT_SETTINGS, ...(parsed.settings || {}) }
        };
      }
    } catch (_) {}
    return {
      schedules: [],
      sleepRecords: [],
      meals: [],
      nutritionPlans: {},
      workOffRecords: {},
      settings: { ...DEFAULT_SETTINGS }
    };
  }

  function saveState() {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
    } catch (_) {}
  }

  // MARK: - 日期格式化辅助

  function toDateInputValue(date) {
    const d = new Date(date);
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return `${y}-${m}-${day}`;
  }

  function toTimeStr(date) {
    const d = new Date(date);
    return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  }

  function isSameDay(a, b) {
    const da = new Date(a);
    const db = new Date(b);
    return da.getFullYear() === db.getFullYear() && da.getMonth() === db.getMonth() && da.getDate() === db.getDate();
  }

  function defaultLeadMinutesFor(date) {
    const wd = new Date(date).getDay();
    const isWeekend = wd === 0 || wd === 6;
    return isWeekend ? state.settings.weekendLeadMinutes : state.settings.weekdayLeadMinutes;
  }

  // MARK: - Web Audio API 离线合成音效 + 静音震动（需求2）

  function playReminderSound(overrideSound = null) {
    const effective = overrideSound || state.settings.selectedSound;
    if (!state.settings.soundEnabled || effective === "muted") {
      if (state.settings.autoVibrateWhenSilent && navigator.vibrate) {
        navigator.vibrate([200, 100, 200]);
      }
      return;
    }

    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      const ctx = new AudioCtx();
      const now = ctx.currentTime;

      const playTone = (freq, start, dur, type = "sine", gainVal = 0.22) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = type;
        osc.frequency.setValueAtTime(freq, start);
        gain.gain.setValueAtTime(0.001, start);
        gain.gain.exponentialRampToValueAtTime(gainVal, start + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.0001, start + dur);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(start);
        osc.stop(start + dur);
      };

      if (effective === "default_chime") {
        playTone(880, now, 0.25, "sine", 0.2);
        playTone(1174.66, now + 0.14, 0.35, "sine", 0.22);
      } else if (effective === "gentle_bell") {
        playTone(523.25, now, 0.6, "triangle", 0.16);
        playTone(659.25, now + 0.1, 0.6, "triangle", 0.14);
        playTone(783.99, now + 0.2, 0.7, "sine", 0.16);
      } else if (effective === "crisp_marimba") {
        playTone(659.25, now, 0.14, "sine", 0.24);
        playTone(783.99, now + 0.12, 0.14, "sine", 0.24);
        playTone(1046.5, now + 0.24, 0.22, "sine", 0.26);
      } else if (effective === "morning_bird") {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = "sine";
        osc.frequency.setValueAtTime(1400, now);
        osc.frequency.exponentialRampToValueAtTime(2200, now + 0.15);
        osc.frequency.exponentialRampToValueAtTime(1700, now + 0.32);
        gain.gain.setValueAtTime(0.001, now);
        gain.gain.exponentialRampToValueAtTime(0.18, now + 0.04);
        gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.35);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(now);
        osc.stop(now + 0.36);
      }
    } catch (_) {}
  }

  // MARK: - 日程冲突检测 & 重复展开（需求1）

  function detectConflicts(candidate, excludingId = null) {
    const cStart = new Date(candidate.startISO).getTime();
    const cEnd = new Date(candidate.endISO).getTime();
    return state.schedules.filter(item => {
      if (item.completed || item.id === candidate.id || item.id === excludingId) return false;
      const iStart = new Date(item.startISO).getTime();
      const iEnd = new Date(item.endISO).getTime();
      return Math.max(cStart, iStart) < Math.min(cEnd, iEnd);
    });
  }

  function suggestNextFreeStart(desiredStartISO, durationMs) {
    let cursor = new Date(desiredStartISO).getTime();
    for (let i = 0; i < 48; i++) {
      const probe = {
        id: "__probe__",
        startISO: new Date(cursor).toISOString(),
        endISO: new Date(cursor + durationMs).toISOString()
      };
      const conflicts = detectConflicts(probe);
      if (conflicts.length === 0) return new Date(cursor);
      const latestEnd = Math.max(...conflicts.map(c => new Date(c.endISO).getTime()));
      cursor = Math.max(latestEnd, cursor + 30 * 60 * 1000);
    }
    return new Date(cursor);
  }

  function getSchedulesForDate(dateObj) {
    const dayStart = new Date(dateObj);
    dayStart.setHours(0, 0, 0, 0);
    const targetWd = dayStart.getDay();
    const targetDayOfMonth = dayStart.getDate();

    return state.schedules
      .filter(item => {
        const s = new Date(item.startISO);
        if (isSameDay(s, dayStart)) return true;
        if (s > dayStart) return false;
        switch (item.recurrence) {
          case "daily": return true;
          case "weekdays": return targetWd >= 1 && targetWd <= 5;
          case "weekends": return targetWd === 0 || targetWd === 6;
          case "weekly": return s.getDay() === targetWd;
          case "monthly": return s.getDate() === targetDayOfMonth;
          default: return false;
        }
      })
      .sort((a, b) => {
        const da = new Date(a.startISO);
        const db = new Date(b.startISO);
        return (da.getHours() * 60 + da.getMinutes()) - (db.getHours() * 60 + db.getMinutes());
      });
  }

  function addSchedulesWithConflictCheck(items) {
    let added = 0;
    const addedItems = [];
    for (const item of items) {
      const conflicts = detectConflicts(item);
      if (conflicts.length === 0 || item.allowOverlapConfirmed) {
        state.schedules.push(item);
        addedItems.push(item);
        added++;
      } else {
        const dur = new Date(item.endISO).getTime() - new Date(item.startISO).getTime();
        const suggested = suggestNextFreeStart(item.startISO, dur);
        conflictQueue.push({ candidate: item, conflicts, suggested });
      }
    }
    if (added > 0) {
      state.schedules.sort((a, b) => new Date(a.startISO) - new Date(b.startISO));
      saveState();
      autoSyncToAppleCalendarIfNeeded(addedItems);
    }
    if (conflictQueue.length > 0 && !currentConflict) {
      showNextConflictModal();
    }
    renderAll();
    return { added, hasConflict: conflictQueue.length > 0 || !!currentConflict };
  }

  function autoSyncToAppleCalendarIfNeeded(items) {
    const toSync = items.filter(item => (item.reminderModeOverride || state.settings.defaultReminderMode) === "apple_calendar");
    if (toSync.length > 0) {
      exportSchedulesToAppleCalendar(toSync);
    }
  }

  function showNextConflictModal() {
    if (conflictQueue.length === 0) {
      currentConflict = null;
      document.getElementById("conflictModal").classList.add("hidden");
      return;
    }
    currentConflict = conflictQueue.shift();
    const names = currentConflict.conflicts.map(c => `「${c.title}」(${toTimeStr(c.startISO)}-${toTimeStr(c.endISO)})`).join("、");
    document.getElementById("conflictDesc").textContent =
      `新日程「${currentConflict.candidate.title}」(${toTimeStr(currentConflict.candidate.startISO)}) 与 ${names} 时间重叠。是否自动调整，还是保留并行日程？`;
    document.getElementById("btnConflictAdjust").textContent = `调整到空闲时间 (${toTimeStr(currentConflict.suggested)})`;
    document.getElementById("conflictModal").classList.remove("hidden");
    playReminderSound();
  }

  // MARK: - 导出苹果日历 .ics & 唤起系统闹钟快捷指令（需求2）

  function exportScheduleToAppleCalendar(item) {
    exportSchedulesToAppleCalendar([item]);
  }

  function exportSchedulesToAppleCalendar(items) {
    if (!items || items.length === 0) return;
    const fmtICS = iso => new Date(iso).toISOString().replace(/[-:]/g, "").split(".")[0] + "Z";
    const rruleMap = {
      daily: "RRULE:FREQ=DAILY",
      weekdays: "RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR",
      weekends: "RRULE:FREQ=WEEKLY;BYDAY=SA,SU",
      weekly: "RRULE:FREQ=WEEKLY",
      monthly: "RRULE:FREQ=MONTHLY"
    };

    const eventsBlock = items.map(item => {
      const lead = item.leadMinutesOverride ?? defaultLeadMinutesFor(item.startISO);
      const rruleLine = rruleMap[item.recurrence] || "";
      return [
        "BEGIN:VEVENT",
        `UID:${item.id}@raina.local`,
        `DTSTAMP:${fmtICS(new Date().toISOString())}`,
        `DTSTART:${fmtICS(item.startISO)}`,
        `DTEND:${fmtICS(item.endISO)}`,
        `SUMMARY:${item.title}`,
        `DESCRIPTION:${item.notes || "由 Raina 离线助理创建"}`,
        rruleLine,
        "BEGIN:VALARM",
        "ACTION:DISPLAY",
        `DESCRIPTION:${item.title}`,
        `TRIGGER:-PT${lead}M`,
        "END:VALARM",
        "END:VEVENT"
      ].filter(Boolean).join("\r\n");
    }).join("\r\n");

    const ics = [
      "BEGIN:VCALENDAR",
      "VERSION:2.0",
      "PRODID:-//Raina Offline Assistant//CN",
      eventsBlock,
      "END:VCALENDAR"
    ].join("\r\n");

    const blob = new Blob([ics], { type: "text/calendar;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = items.length === 1 ? `${items[0].title}.ics` : `Raina-${items.length}条日程.ics`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1500);
    showToast(items.length === 1 ? "已唤起苹果日历导入，点「添加」即可同步" : `已合并 ${items.length} 条日程，点「全部添加」一键导入苹果日历`, 4000);
  }

  function openAppleAlarmShortcut(title, dateISO) {
    const payload = encodeURIComponent(`${toTimeStr(dateISO)}|${title}`);
    window.location.href = `shortcuts://run-shortcut?name=RainaSetAlarm&input=text&text=${payload}`;
  }

  // MARK: - 饮食、热量与 8 小时进食窗（需求5）

  function getTodayKey(date = new Date()) {
    return toDateInputValue(date);
  }

  function getNutritionPlan(dateKey = getTodayKey()) {
    return state.nutritionPlans[dateKey] || { plannedFirstMealISO: null, actualFirstMealISO: null };
  }

  function setPlannedFirstMeal(dateObj) {
    const key = getTodayKey(dateObj);
    const plan = getNutritionPlan(key);
    plan.plannedFirstMealISO = dateObj.toISOString();
    state.nutritionPlans[key] = plan;
    saveState();
  }

  function logMeal(mealType, foodDescription, dateObj = new Date(), manualCal = null) {
    const calories = manualCal || window.RainaNLU.estimateCalories(foodDescription);
    const record = {
      id: "meal-" + Date.now() + "-" + Math.random().toString(16).slice(2),
      mealType,
      foodDescription,
      calories,
      timestampISO: dateObj.toISOString()
    };
    state.meals.unshift(record);

    const key = getTodayKey(dateObj);
    const plan = getNutritionPlan(key);
    if (!plan.actualFirstMealISO || new Date(dateObj) < new Date(plan.actualFirstMealISO)) {
      plan.actualFirstMealISO = dateObj.toISOString();
      state.nutritionPlans[key] = plan;
    }
    saveState();
    return record;
  }

  function getEatingWindowDeadline(dateKey = getTodayKey()) {
    const plan = getNutritionPlan(dateKey);
    const anchor = plan.actualFirstMealISO || plan.plannedFirstMealISO;
    if (!anchor) return null;
    return new Date(new Date(anchor).getTime() + state.settings.eatingWindowHours * 3600 * 1000);
  }

  function getDayCalories(dateObj) {
    return state.meals
      .filter(m => isSameDay(m.timestampISO, dateObj))
      .reduce((sum, m) => sum + m.calories, 0);
  }

  function getWeeklyCalorieStats() {
    const today = new Date();
    const daily = [];
    let total = 0;
    let recordedDays = 0;
    for (let offset = 6; offset >= 0; offset--) {
      const d = new Date(today);
      d.setDate(today.getDate() - offset);
      const dayMeals = state.meals.filter(m => isSameDay(m.timestampISO, d));
      const cal = dayMeals.reduce((s, m) => s + m.calories, 0);
      daily.push({ label: `${d.getMonth() + 1}/${d.getDate()}`, calories: cal });
      total += cal;
      if (dayMeals.length > 0) recordedDays++;
    }
    return {
      total,
      average: recordedDays > 0 ? Math.round(total / recordedDays) : 0,
      recordedDays,
      daily
    };
  }

  // MARK: - 下班打卡与 40 分钟洗澡提醒（需求6）

  function confirmWorkOff(dateObj = new Date()) {
    const key = getTodayKey(dateObj);
    const showerTime = new Date(dateObj.getTime() + state.settings.showerDelayMinutes * 60 * 1000);
    state.workOffRecords[key] = {
      workOffISO: dateObj.toISOString(),
      showerISO: showerTime.toISOString(),
      showerDone: false
    };
    saveState();
    return state.workOffRecords[key];
  }

  // MARK: - 23:00 情绪价值日报生成（需求3、6）

  function generateDailyReport() {
    const today = new Date();
    const items = getSchedulesForDate(today);
    const done = items.filter(i => i.completed).length;
    const intake = getDayCalories(today);
    const deficit = state.settings.dailyCalorieTarget - intake;
    const sleep = state.sleepRecords[0];
    const workOff = state.workOffRecords[getTodayKey(today)];

    const lines = [];
    lines.push(items.length > 0 ? `📋 今日完成了 ${done}/${items.length} 项日程。` : "📋 今天日程轻松留白，也是很好的自我充电。");
    if (intake > 0) {
      lines.push(deficit >= 0
        ? `🥗 今日摄入 ${intake} 千卡，制造了 ${deficit} 千卡热量缺口，自律得很漂亮！`
        : `🥗 今日摄入 ${intake} 千卡（超出目标 ${-deficit} 千卡），偶尔吃顿好的也是能量补给，明天轻盈回来就好~`);
    }
    if (sleep) {
      const totalHrs = ((sleep.deep + sleep.light + sleep.rem) / 60).toFixed(1);
      lines.push(`😴 最近睡眠 ${totalHrs} 小时（深睡 ${sleep.deep} 分钟）。`);
    }
    if (workOff) {
      lines.push(`💼 今日 ${toTimeStr(workOff.workOffISO)} 下班，${workOff.showerDone ? "已舒舒服服洗完澡啦" : "记得洗个热水澡放松一下"}。`);
    }

    if (items.length > 0 && done === items.length) {
      lines.push("🌙 今天把计划都稳稳拿下了，你真的超可靠！23 点啦，放下手机钻进被窝，晚安 ✨");
    } else if (deficit >= 200) {
      lines.push("🌙 忙碌了一天还坚持照顾好自己的饮食节奏，已经非常了不起了。23 点啦，允许自己彻底关机休息，晚安 💛");
    } else {
      lines.push("🌙 不管今天有没有按计划走完，认真生活到现在的你已经很棒啦。23 点了，早点上床睡觉，把烦恼留给明天，晚安 🌙");
    }
    return lines.join("\n");
  }

  // MARK: - 语音/自然语言统一指令处理（需求1、5、6、8）

  function executeCommand(rawText) {
    const intent = window.RainaNLU.parseVoiceCommand(rawText);
    let reply = "";

    switch (intent.type) {
      case "create_schedules": {
        const res = addSchedulesWithConflictCheck(intent.items);
        const listDesc = intent.items.map(i => `• ${toDateInputValue(i.startISO)} ${toTimeStr(i.startISO)} ${i.title}`).join("\n");
        if (res.hasConflict) {
          reply = `已解析出 ${intent.items.length} 条日程，检测到时间重叠，请在弹窗中选择调整或保留并行：\n${listDesc}`;
        } else {
          reply = `✅ 已添加 ${res.added} 条日程：\n${listDesc}`;
          showToast(`✅ 已添加 ${res.added} 条日程`);
          playReminderSound();
        }
        break;
      }
      case "view_schedules": {
        const list = getSchedulesForDate(intent.targetDay);
        selectedScheduleDateStr = toDateInputValue(intent.targetDay);
        reply = list.length === 0
          ? "那天暂时没有日程安排，可以轻松休息~"
          : "查到以下日程：\n" + list.map(i => `• ${toTimeStr(i.startISO)} ${i.title}`).join("\n");
        break;
      }
      case "postpone_schedule": {
        const target = findScheduleByKeyword(intent.keyword, intent.rawText || rawText);
        if (!target) {
          reply = "目前没有找到可推迟的待办日程，先语音添加一条日程吧~";
        } else {
          const dur = new Date(target.endISO).getTime() - new Date(target.startISO).getTime();
          const newStart = intent.newDate
            ? intent.newDate
            : new Date(new Date(target.startISO).getTime() + (intent.delayMs || 30 * 60 * 1000));
          target.startISO = newStart.toISOString();
          target.endISO = new Date(newStart.getTime() + dur).toISOString();
          saveState();
          autoSyncToAppleCalendarIfNeeded([target]);
          playReminderSound();
          reply = `✅ 已将「${target.title}」推迟到 ${toDateInputValue(newStart)} ${toTimeStr(newStart)}！`;
          showToast(`已推迟「${target.title}」到 ${toTimeStr(newStart)}`);
        }
        break;
      }
      case "edit_schedule": {
        const target = findScheduleByKeyword(intent.keyword, rawText);
        if (!target || !intent.newDate) {
          reply = "未找到可修改的日程或未听清新的时间。";
        } else {
          const dur = new Date(target.endISO).getTime() - new Date(target.startISO).getTime();
          target.startISO = intent.newDate.toISOString();
          target.endISO = new Date(intent.newDate.getTime() + dur).toISOString();
          saveState();
          reply = `已将「${target.title}」修改到 ${toDateInputValue(intent.newDate)} ${toTimeStr(intent.newDate)}。`;
        }
        break;
      }
      case "delete_schedule": {
        const target = findScheduleByKeyword(intent.keyword, rawText);
        if (!target) {
          reply = `未找到要删除的日程“${intent.keyword}”。`;
        } else {
          state.schedules = state.schedules.filter(s => s.id !== target.id);
          saveState();
          reply = `已删除日程「${target.title}」。`;
        }
        break;
      }
      case "set_planned_meal": {
        setPlannedFirstMeal(intent.time);
        const deadline = getEatingWindowDeadline(getTodayKey(intent.time));
        reply = `已记录今日计划首餐时间 ${toTimeStr(intent.time)}，${state.settings.eatingWindowHours} 小时进食窗截止到 ${toTimeStr(deadline)}。`;
        break;
      }
      case "log_meal": {
        const rec = logMeal(intent.mealType, intent.foodDescription, intent.time);
        const deficit = state.settings.dailyCalorieTarget - getDayCalories(intent.time);
        reply = `已记录${MEAL_LABELS[rec.mealType]}：${rec.foodDescription}（约 ${rec.calories} 千卡）。今日热量缺口：${deficit} 千卡。`;
        break;
      }
      case "confirm_work_off": {
        const rec = confirmWorkOff(intent.time);
        reply = `辛苦啦！已记录 ${toTimeStr(rec.workOffISO)} 下班，将在 ${toTimeStr(rec.showerISO)}（${state.settings.showerDelayMinutes} 分钟后）提醒你洗澡。`;
        break;
      }
      case "update_setting": {
        state.settings[intent.setting.key] = intent.setting.value;
        saveState();
        if (intent.setting.key === "selectedSound") playReminderSound(intent.setting.value);
        reply = `⚙️ ${intent.setting.label}`;
        break;
      }
      default:
        reply = `我听到了：“${rawText}”。你可以试试说：\n• 明天上午9点开会，然后下午3点健身\n• 早餐吃了两个水煮蛋和一杯无糖豆浆\n• 我下班了\n• 把周末提前提醒改成20分钟`;
    }

    document.getElementById("voiceFeedback").textContent = reply;
    renderAll();
  }

  function findScheduleByKeyword(kw, fullText = "") {
    const active = state.schedules.filter(s => !s.completed);
    if (active.length === 0) return null;

    const searchPool = `${kw || ""} ${fullText || ""}`.trim();
    if (searchPool) {
      // 1. 精确包含匹配
      const exact = active.find(s => (kw && s.title.includes(kw)) || searchPool.includes(s.title));
      if (exact) return exact;

      // 2. 双向二字及以上公共词匹配（如日程“拿外卖”匹配“外卖延迟了推迟10分钟”）
      let bestItem = null;
      let bestScore = 0;
      for (const item of active) {
        const title = item.title.replace(/[\s，,。！？]/g, "");
        let score = 0;
        for (let len = Math.min(4, title.length); len >= 2; len--) {
          for (let i = 0; i <= title.length - len; i++) {
            const sub = title.slice(i, i + len);
            if (searchPool.includes(sub)) {
              score = Math.max(score, len);
            }
          }
        }
        if (score > bestScore) {
          bestScore = score;
          bestItem = item;
        }
      }
      if (bestItem && bestScore >= 2) return bestItem;
    }

    // 3. 若未提具体日程名（如直接说“推迟10分钟”），自动选择距离当前最近的一条未完成日程
    const now = Date.now();
    return [...active].sort((a, b) =>
      Math.abs(new Date(a.startISO).getTime() - now) - Math.abs(new Date(b.startISO).getTime() - now)
    )[0];
  }

  // MARK: - URL 参数接收苹果健康睡眠数据（供「快捷指令」无缝同步）

  function checkURLHealthImport() {
    const params = new URLSearchParams(window.location.search);
    if (params.has("wake") || params.has("deep")) {
      const todayStr = getTodayKey();
      const record = {
        id: "sleep-" + Date.now(),
        date: todayStr,
        bedTime: params.get("bed") || "23:30",
        wakeTime: params.get("wake") || toTimeStr(new Date()),
        deep: parseInt(params.get("deep") || "80", 10),
        light: parseInt(params.get("light") || "280", 10),
        rem: parseInt(params.get("rem") || "75", 10)
      };
      state.sleepRecords = [record, ...state.sleepRecords.filter(r => r.date !== todayStr)];
      saveState();
      history.replaceState({}, "", window.location.pathname);
      showToast("已从苹果健康快捷指令同步今日睡眠（仅存本地）");
    }
  }

  function isWithin30MinOfWakeup() {
    const todaySleep = state.sleepRecords.find(r => r.date === getTodayKey());
    if (!todaySleep || !todaySleep.wakeTime) return false;
    const [h, m] = todaySleep.wakeTime.split(":").map(Number);
    const wakeDate = new Date();
    wakeDate.setHours(h, m, 0, 0);
    const diffMin = (Date.now() - wakeDate.getTime()) / 60000;
    return diffMin >= 0 && diffMin <= 30;
  }

  // MARK: - 主动消息定时巡检器（需求2、3、5、6）

  function runProactiveCheck() {
    const now = new Date();
    const todayKey = getTodayKey(now);
    const hhmm = toTimeStr(now);

    // 1. 日程到期提醒
    if (state.settings.enableScheduleReminder) {
      for (const item of getSchedulesForDate(now)) {
        if (item.completed) continue;
        const lead = item.leadMinutesOverride ?? defaultLeadMinutesFor(item.startISO);
        const start = new Date(item.startISO);
        const trigger = new Date(start.getTime() - lead * 60000);
        const diffSec = (now.getTime() - trigger.getTime()) / 1000;
        const key = `sch-${item.id}-${todayKey}`;
        if (diffSec >= 0 && diffSec < 90 && !firedReminderKeys.has(key)) {
          firedReminderKeys.add(key);
          fireProactiveAlert(`⏰ 日程提醒：${item.title}`, lead > 0 ? `还有 ${lead} 分钟开始` : "现在开始！", item.soundOverride);
        }
      }
    }

    // 2. 中午 12:00 询问早餐
    if (state.settings.enableNoonBreakfastAsk && hhmm === "12:00") {
      const key = `noon-${todayKey}`;
      if (!firedReminderKeys.has(key)) {
        firedReminderKeys.add(key);
        fireProactiveAlert("☀️ 中午 12 点啦", "早上几点吃的早餐、吃了些什么呢？点右下角语音告诉我吧~");
      }
    }

    // 3. 8 小时进食窗截止提醒
    if (state.settings.enableEatingWindowReminder) {
      const deadline = getEatingWindowDeadline(todayKey);
      if (deadline) {
        const diffMin = (deadline.getTime() - now.getTime()) / 60000;
        const warnKey = `eat-warn-${todayKey}`;
        const endKey = `eat-end-${todayKey}`;
        if (diffMin <= 30 && diffMin > 28 && !firedReminderKeys.has(warnKey)) {
          firedReminderKeys.add(warnKey);
          fireProactiveAlert("⏳ 进食窗还有 30 分钟", "8 小时进食时间窗即将结束，需要再补充点温水或轻食吗？");
        }
        if (diffMin <= 0 && diffMin > -2 && !firedReminderKeys.has(endKey)) {
          firedReminderKeys.add(endKey);
          fireProactiveAlert("🍽️ 今日 8 小时进食窗已截止", "自律真棒！现在进入轻断食休息时间，晚上多喝温水哦。");
        }
      }
    }

    // 4. 下班后 40 分钟洗澡提醒
    if (state.settings.enableWorkOffShower) {
      const workOff = state.workOffRecords[todayKey];
      if (workOff && !workOff.showerDone) {
        const diffSec = (now.getTime() - new Date(workOff.showerISO).getTime()) / 1000;
        const key = `shower-${todayKey}`;
        if (diffSec >= 0 && diffSec < 90 && !firedReminderKeys.has(key)) {
          firedReminderKeys.add(key);
          fireProactiveAlert("🛁 该去洗个热水澡啦", `下班已经 ${state.settings.showerDelayMinutes} 分钟了，洗去一天的疲惫吧~`);
        }
      }
    }

    // 5. 每日 23:00 总结日报 + 上床睡觉提醒
    if (state.settings.enableDailyReport23PM && hhmm === "23:00") {
      const key = `report23-${todayKey}`;
      if (!firedReminderKeys.has(key)) {
        firedReminderKeys.add(key);
        fireProactiveAlert("🌙 23 点总结与晚安提醒", generateDailyReport());
      }
    }
  }

  function fireProactiveAlert(title, body, soundOverride = null) {
    playReminderSound(soundOverride);
    if ("Notification" in window && Notification.permission === "granted") {
      try { new Notification(title, { body }); } catch (_) {}
    }
    showToast(`${title}：${body.split("\n")[0]}`, 5000);
  }

  function showToast(msg, duration = 2800) {
    const el = document.getElementById("toast");
    el.textContent = msg;
    el.classList.remove("hidden");
    clearTimeout(el._timer);
    el._timer = setTimeout(() => el.classList.add("hidden"), duration);
  }

  // MARK: - 界面渲染

  function renderAll() {
    renderToday();
    renderSchedules();
    renderHealthAndDiet();
    renderSettings();
  }

  function renderToday() {
    const today = new Date();
    const todayKey = getTodayKey(today);

    // 起床 30 分钟询问卡片
    const plan = getNutritionPlan(todayKey);
    const showWakeAsk = state.settings.enableWakeupMealAsk && isWithin30MinOfWakeup() && !plan.plannedFirstMealISO;
    document.getElementById("wakeupAskCard").classList.toggle("hidden", !showWakeAsk);

    // 睡眠卡片
    const latestSleep = state.sleepRecords[0];
    document.getElementById("todaySleepMain").textContent = latestSleep
      ? `${((latestSleep.deep + latestSleep.light + latestSleep.rem) / 60).toFixed(1)} 小时`
      : "未录入";
    document.getElementById("todaySleepSub").textContent = latestSleep
      ? `深睡 ${latestSleep.deep}m · 浅睡 ${latestSleep.light}m`
      : "健康页可同步/录入";

    // 8h 进食窗卡片
    const deadline = getEatingWindowDeadline(todayKey);
    const deficit = state.settings.dailyCalorieTarget - getDayCalories(today);
    document.getElementById("todayEatingMain").textContent = deadline ? `截止 ${toTimeStr(deadline)}` : "未开始";
    document.getElementById("todayEatingSub").textContent = `今日热量缺口 ${deficit} kcal`;

    // 下班卡片
    const workOff = state.workOffRecords[todayKey];
    document.getElementById("workOffStatus").textContent = workOff
      ? `已于 ${toTimeStr(workOff.workOffISO)} 下班 · ${toTimeStr(workOff.showerISO)} 提醒洗澡`
      : `确认下班后，${state.settings.showerDelayMinutes} 分钟后提醒洗澡`;
    document.getElementById("btnWorkOffNow").textContent = workOff ? "更新下班" : "我下班了";

    // 今日日程
    const items = getSchedulesForDate(today);
    document.getElementById("todayScheduleCount").textContent = `今日日程 (${items.length})`;
    const container = document.getElementById("todayScheduleList");
    if (items.length === 0) {
      container.innerHTML = `<div class="empty-hint">今天暂无安排，点右下角麦克风说出你的计划吧~</div>`;
    } else {
      container.innerHTML = items.map(item => `
        <div class="schedule-mini-row">
          <button class="check-btn ${item.completed ? "done" : ""}" data-toggle-id="${item.id}">${item.completed ? "✓" : ""}</button>
          <div class="mini-info">
            <div class="mini-title ${item.completed ? "strike" : ""}">${escapeHtml(item.title)}</div>
            <div class="mini-sub">${toTimeStr(item.startISO)} - ${toTimeStr(item.endISO)} ${item.recurrence !== "none" ? "· " + RECURRENCE_LABELS[item.recurrence] : ""}</div>
          </div>
          ${item.allowOverlapConfirmed ? '<span class="pill warn">并行</span>' : ""}
        </div>
      `).join("");
    }

    // 23 点日报预览
    document.getElementById("dailyReportPreview").textContent = generateDailyReport();
  }

  function renderSchedules() {
    document.getElementById("scheduleDatePicker").value = selectedScheduleDateStr;
    const [y, m, d] = selectedScheduleDateStr.split("-").map(Number);
    const items = getSchedulesForDate(new Date(y, m - 1, d));
    const listEl = document.getElementById("scheduleFullList");

    if (items.length === 0) {
      listEl.innerHTML = `<div class="card empty-hint">当天暂无日程。点右上角「+ 新建」或使用语音添加（支持长语音自动拆成多条）。</div>`;
      return;
    }

    listEl.innerHTML = items.map(item => {
      const mode = item.reminderModeOverride || state.settings.defaultReminderMode;
      const lead = item.leadMinutesOverride ?? defaultLeadMinutesFor(item.startISO);
      return `
        <div class="card schedule-card">
          <div class="row-between">
            <div class="row-gap">
              <button class="check-btn ${item.completed ? "done" : ""}" data-toggle-id="${item.id}">${item.completed ? "✓" : ""}</button>
              <div>
                <div class="item-title ${item.completed ? "strike" : ""}">${escapeHtml(item.title)}</div>
                <div class="item-sub">${toTimeStr(item.startISO)} - ${toTimeStr(item.endISO)} · ${RECURRENCE_LABELS[item.recurrence]}</div>
                <div class="item-meta">${MODE_LABELS[mode]} · 提前 ${lead} 分钟</div>
              </div>
            </div>
            ${item.allowOverlapConfirmed ? '<span class="pill warn">并行</span>' : ""}
          </div>
          <div class="card-actions">
            <button class="chip-btn" data-edit-id="${item.id}">编辑</button>
            <button class="chip-btn" data-postpone-id="${item.id}">推迟30分</button>
            <button class="chip-btn" data-ics-id="${item.id}">导入苹果日历</button>
            <button class="chip-btn" data-alarm-id="${item.id}">设系统闹钟</button>
            <button class="chip-btn danger" data-delete-id="${item.id}">删除</button>
          </div>
        </div>
      `;
    }).join("");
  }

  function renderHealthAndDiet() {
    const today = new Date();
    const todayKey = getTodayKey(today);

    // 睡眠列表
    const sleepEl = document.getElementById("sleepList");
    if (state.sleepRecords.length === 0) {
      sleepEl.innerHTML = `<div class="empty-hint">暂无睡眠记录，可手动录入或通过苹果「快捷指令」同步 Apple Health。</div>`;
    } else {
      sleepEl.innerHTML = state.sleepRecords.slice(0, 5).map(s => {
        const total = s.deep + s.light + s.rem;
        return `
          <div class="sleep-row">
            <div class="row-between">
              <strong>${s.date}</strong>
              <span class="accent-text">${(total / 60).toFixed(1)} 小时</span>
            </div>
            <div class="item-sub">入睡 ${s.bedTime} · 起床 ${s.wakeTime}</div>
            <div class="item-meta">深睡 ${s.deep}m · 浅睡 ${s.light}m · REM ${s.rem}m</div>
          </div>
        `;
      }).join("");
    }

    // 今日饮食与热量缺口
    const intake = getDayCalories(today);
    const deficit = state.settings.dailyCalorieTarget - intake;
    const deadline = getEatingWindowDeadline(todayKey);
    document.getElementById("dietTodayIntake").textContent = `${intake} kcal`;
    document.getElementById("dietTodayDeficit").textContent = `${deficit} kcal`;
    document.getElementById("dietTodayDeficit").style.color = deficit >= 0 ? "#22c55e" : "#f87171";
    document.getElementById("dietWindowDeadline").textContent = deadline ? toTimeStr(deadline) : "记录首餐后自动计算";

    const todayMeals = state.meals.filter(m => isSameDay(m.timestampISO, today));
    const mealsEl = document.getElementById("todayMealList");
    mealsEl.innerHTML = todayMeals.length === 0
      ? `<div class="empty-hint">今天还没有记录饮食</div>`
      : todayMeals.map(m => `
          <div class="meal-row">
            <div>
              <span class="pill teal">${MEAL_LABELS[m.mealType]}</span>
              <span>${escapeHtml(m.foodDescription)}</span>
              <span class="item-meta">${toTimeStr(m.timestampISO)}</span>
            </div>
            <strong>${m.calories} kcal</strong>
          </div>
        `).join("");

    // 近 7 天统计
    const stats = getWeeklyCalorieStats();
    document.getElementById("weekTotalCal").textContent = `${stats.total} kcal`;
    document.getElementById("weekAvgCal").textContent = `${stats.average} kcal/天`;
    const maxCal = Math.max(state.settings.dailyCalorieTarget, ...stats.daily.map(d => d.calories), 1);
    document.getElementById("weeklyChart").innerHTML = stats.daily.map(d => {
      const pct = Math.min(100, Math.round((d.calories / maxCal) * 100));
      return `
        <div class="bar-row">
          <span class="bar-label">${d.label}</span>
          <div class="bar-track"><div class="bar-fill" style="width:${pct}%"></div></div>
          <span class="bar-val">${d.calories}</span>
        </div>
      `;
    }).join("");
  }

  function renderSettings() {
    const s = state.settings;
    document.getElementById("setReminderMode").value = s.defaultReminderMode;
    document.getElementById("setSoundEnabled").checked = s.soundEnabled;
    document.getElementById("setSoundOption").value = s.selectedSound;
    document.getElementById("setAutoVibrate").checked = s.autoVibrateWhenSilent;
    document.getElementById("setWeekdayLead").value = s.weekdayLeadMinutes;
    document.getElementById("setWeekendLead").value = s.weekendLeadMinutes;
    document.getElementById("setCalorieTarget").value = s.dailyCalorieTarget;
    document.getElementById("setEatingHours").value = s.eatingWindowHours;
    document.getElementById("setShowerDelay").value = s.showerDelayMinutes;

    document.getElementById("setEnableSchedule").checked = s.enableScheduleReminder;
    document.getElementById("setEnableWakeup").checked = s.enableWakeupMealAsk;
    document.getElementById("setEnableNoon").checked = s.enableNoonBreakfastAsk;
    document.getElementById("setEnableEating").checked = s.enableEatingWindowReminder;
    document.getElementById("setEnableShower").checked = s.enableWorkOffShower;
    document.getElementById("setEnableReport23").checked = s.enableDailyReport23PM;
    document.getElementById("setEnableExtra").checked = s.enableExtraProactive;
  }

  function escapeHtml(str) {
    return String(str).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }

  // MARK: - 绑定事件

  function bindEvents() {
    // 底部导航切换
    document.querySelectorAll(".tab-btn").forEach(btn => {
      btn.addEventListener("click", () => {
        activeTab = btn.dataset.tab;
        document.querySelectorAll(".tab-btn").forEach(b => b.classList.toggle("active", b === btn));
        document.querySelectorAll(".tab-view").forEach(v => v.classList.toggle("active", v.id === `tab-${activeTab}`));
      });
    });

    // 日程列表操作代理
    document.body.addEventListener("click", e => {
      const toggleId = e.target.closest("[data-toggle-id]")?.dataset.toggleId;
      if (toggleId) {
        const item = state.schedules.find(s => s.id === toggleId);
        if (item) { item.completed = !item.completed; saveState(); renderAll(); }
        return;
      }
      const delId = e.target.closest("[data-delete-id]")?.dataset.deleteId;
      if (delId) {
        state.schedules = state.schedules.filter(s => s.id !== delId);
        saveState(); renderAll(); showToast("已删除日程");
        return;
      }
      const postId = e.target.closest("[data-postpone-id]")?.dataset.postponeId;
      if (postId) {
        const item = state.schedules.find(s => s.id === postId);
        if (item) {
          item.startISO = new Date(new Date(item.startISO).getTime() + 30 * 60000).toISOString();
          item.endISO = new Date(new Date(item.endISO).getTime() + 30 * 60000).toISOString();
          saveState(); renderAll(); showToast("已推迟 30 分钟");
        }
        return;
      }
      const icsId = e.target.closest("[data-ics-id]")?.dataset.icsId;
      if (icsId) {
        const item = state.schedules.find(s => s.id === icsId);
        if (item) exportScheduleToAppleCalendar(item);
        return;
      }
      const alarmId = e.target.closest("[data-alarm-id]")?.dataset.alarmId;
      if (alarmId) {
        const item = state.schedules.find(s => s.id === alarmId);
        if (item) openAppleAlarmShortcut(item.title, item.startISO);
        return;
      }
      const editId = e.target.closest("[data-edit-id]")?.dataset.editId;
      if (editId) {
        const item = state.schedules.find(s => s.id === editId);
        if (item) openScheduleEditor(item);
      }
    });

    // 起床计划首餐确认
    document.getElementById("btnConfirmWakeMeal").addEventListener("click", () => {
      const timeVal = document.getElementById("wakeMealTimeInput").value || "09:30";
      const [h, m] = timeVal.split(":").map(Number);
      const d = new Date();
      d.setHours(h, m, 0, 0);
      setPlannedFirstMeal(d);
      renderAll();
      showToast("已保存今日计划首餐时间与 8 小时进食窗");
    });

    // 下班打卡
    document.getElementById("btnWorkOffNow").addEventListener("click", () => {
      const rec = confirmWorkOff(new Date());
      renderAll();
      showToast(`已记录 ${toTimeStr(rec.workOffISO)} 下班，${toTimeStr(rec.showerISO)} 提醒洗澡`);
    });

    // 日期选择
    document.getElementById("scheduleDatePicker").addEventListener("change", e => {
      selectedScheduleDateStr = e.target.value;
      renderSchedules();
    });

    // 新建日程按钮
    document.getElementById("btnAddSchedule").addEventListener("click", () => openScheduleEditor(null));
    document.getElementById("btnCloseScheduleModal").addEventListener("click", () => {
      document.getElementById("scheduleModal").classList.add("hidden");
    });
    document.getElementById("scheduleForm").addEventListener("submit", e => {
      e.preventDefault();
      const title = document.getElementById("schTitle").value.trim() || "待办日程";
      const dateStr = document.getElementById("schDate").value;
      const startTime = document.getElementById("schStart").value;
      const endTime = document.getElementById("schEnd").value;
      const recurrence = document.getElementById("schRecurrence").value;
      const modeOverride = document.getElementById("schModeOverride").value || null;
      const leadRaw = document.getElementById("schLeadOverride").value;
      const leadOverride = leadRaw !== "" ? parseInt(leadRaw, 10) : null;
      const soundOverride = document.getElementById("schSoundOverride").value || null;

      const startISO = new Date(`${dateStr}T${startTime}:00`).toISOString();
      const endISO = new Date(`${dateStr}T${endTime}:00`).toISOString();

      if (editingScheduleId) {
        const existing = state.schedules.find(s => s.id === editingScheduleId);
        if (existing) {
          Object.assign(existing, { title, startISO, endISO, recurrence, reminderModeOverride: modeOverride, leadMinutesOverride: leadOverride, soundOverride });
          saveState();
          renderAll();
          showToast("日程已更新");
        }
      } else {
        const newItem = {
          id: "sch-" + Date.now(),
          title, startISO, endISO, recurrence, notes: "", completed: false,
          reminderModeOverride: modeOverride, leadMinutesOverride: leadOverride, soundOverride,
          allowOverlapConfirmed: false
        };
        addSchedulesWithConflictCheck([newItem]);
      }
      document.getElementById("scheduleModal").classList.add("hidden");
    });

    // 冲突弹窗按钮
    document.getElementById("btnConflictAdjust").addEventListener("click", () => {
      if (!currentConflict) return;
      const item = currentConflict.candidate;
      const dur = new Date(item.endISO).getTime() - new Date(item.startISO).getTime();
      item.startISO = currentConflict.suggested.toISOString();
      item.endISO = new Date(currentConflict.suggested.getTime() + dur).toISOString();
      state.schedules.push(item);
      state.schedules.sort((a, b) => new Date(a.startISO) - new Date(b.startISO));
      saveState();
      autoSyncToAppleCalendarIfNeeded([item]);
      showToast(`已调整到 ${toTimeStr(item.startISO)}`);
      showNextConflictModal();
      renderAll();
    });
    document.getElementById("btnConflictParallel").addEventListener("click", () => {
      if (!currentConflict) return;
      const item = currentConflict.candidate;
      item.allowOverlapConfirmed = true;
      state.schedules.push(item);
      state.schedules.sort((a, b) => new Date(a.startISO) - new Date(b.startISO));
      saveState();
      autoSyncToAppleCalendarIfNeeded([item]);
      showToast("已保留并行重叠日程");
      showNextConflictModal();
      renderAll();
    });
    document.getElementById("btnConflictCancel").addEventListener("click", () => {
      showNextConflictModal();
    });

    // 饮食录入
    document.getElementById("mealForm").addEventListener("submit", e => {
      e.preventDefault();
      const type = document.getElementById("mealTypeInput").value;
      const desc = document.getElementById("mealDescInput").value.trim();
      const timeVal = document.getElementById("mealTimeInput").value;
      if (!desc) return;
      const d = new Date();
      if (timeVal) {
        const [h, m] = timeVal.split(":").map(Number);
        d.setHours(h, m, 0, 0);
      }
      const rec = logMeal(type, desc, d);
      document.getElementById("mealDescInput").value = "";
      renderAll();
      showToast(`已记录，预估 ${rec.calories} 千卡`);
    });

    // 睡眠手动录入
    document.getElementById("sleepForm").addEventListener("submit", e => {
      e.preventDefault();
      const todayStr = getTodayKey();
      const rec = {
        id: "sleep-" + Date.now(),
        date: todayStr,
        bedTime: document.getElementById("sleepBedInput").value || "23:30",
        wakeTime: document.getElementById("sleepWakeInput").value || "07:30",
        deep: parseInt(document.getElementById("sleepDeepInput").value || "90", 10),
        light: parseInt(document.getElementById("sleepLightInput").value || "280", 10),
        rem: parseInt(document.getElementById("sleepRemInput").value || "80", 10)
      };
      state.sleepRecords = [rec, ...state.sleepRecords.filter(r => r.date !== todayStr)];
      saveState();
      renderAll();
      showToast("睡眠数据已保存到本机");
    });

    // 设置项变更
    const bindSetting = (id, key, parser = v => v) => {
      const el = document.getElementById(id);
      el.addEventListener("change", () => {
        state.settings[key] = el.type === "checkbox" ? el.checked : parser(el.value);
        saveState();
        if (key === "selectedSound") playReminderSound(state.settings.selectedSound);
        renderAll();
      });
    };
    bindSetting("setReminderMode", "defaultReminderMode");
    bindSetting("setSoundEnabled", "soundEnabled");
    bindSetting("setSoundOption", "selectedSound");
    bindSetting("setAutoVibrate", "autoVibrateWhenSilent");
    bindSetting("setWeekdayLead", "weekdayLeadMinutes", Number);
    bindSetting("setWeekendLead", "weekendLeadMinutes", Number);
    bindSetting("setCalorieTarget", "dailyCalorieTarget", Number);
    bindSetting("setEatingHours", "eatingWindowHours", Number);
    bindSetting("setShowerDelay", "showerDelayMinutes", Number);
    bindSetting("setEnableSchedule", "enableScheduleReminder");
    bindSetting("setEnableWakeup", "enableWakeupMealAsk");
    bindSetting("setEnableNoon", "enableNoonBreakfastAsk");
    bindSetting("setEnableEating", "enableEatingWindowReminder");
    bindSetting("setEnableShower", "enableWorkOffShower");
    bindSetting("setEnableReport23", "enableDailyReport23PM");
    bindSetting("setEnableExtra", "enableExtraProactive");

    document.getElementById("btnTestSound").addEventListener("click", () => {
      playReminderSound();
      showToast("已试听当前提示音");
    });

    const btnReqNotif = document.getElementById("btnRequestNotifPermission");
    if (btnReqNotif) {
      btnReqNotif.addEventListener("click", async () => {
        if (!("Notification" in window)) {
          showToast("当前浏览器不支持弹窗通知，建议点日程里的「导入苹果日历」获得系统强提醒", 4500);
          return;
        }
        const perm = await Notification.requestPermission();
        if (perm === "granted") {
          showToast("✅ 弹窗通知已开启！");
          playReminderSound();
          try { new Notification("Raina 提醒测试", { body: "太好了，手机弹窗通知已生效！" }); } catch (_) {}
        } else {
          showToast("未获得通知权限，请在 iPhone 设置 → 通知 → Raina 中开启", 4500);
        }
      });
    }

    // 导出 / 清空数据
    document.getElementById("btnExportData").addEventListener("click", () => {
      const blob = new Blob([JSON.stringify(state, null, 2)], { type: "application/json" });
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `raina-backup-${getTodayKey()}.json`;
      a.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    });
    document.getElementById("btnWipeData").addEventListener("click", () => {
      if (confirm("确认清空全部本地日程、饮食、睡眠和设置？此操作不可恢复。")) {
        localStorage.removeItem(STORAGE_KEY);
        state = loadState();
        renderAll();
        showToast("已清空全部本地数据");
      }
    });

    // 悬浮语音助手弹窗
    document.getElementById("fabVoice").addEventListener("click", () => {
      document.getElementById("voiceModal").classList.remove("hidden");
      document.getElementById("voiceTextInput").focus();
    });
    document.getElementById("btnCloseVoiceModal").addEventListener("click", () => {
      stopWebSpeech();
      document.getElementById("voiceModal").classList.add("hidden");
    });
    document.getElementById("btnRunVoiceText").addEventListener("click", () => {
      const input = document.getElementById("voiceTextInput");
      const text = input.value.trim();
      if (!text) {
        showToast("请先点上方输入框，用 iPhone 键盘右下角麦克风说出日程内容", 3500);
        input.focus();
        return;
      }
      executeCommand(text);
      input.value = "";
    });
    document.getElementById("voiceTextInput").addEventListener("keydown", e => {
      if (e.key === "Enter" && !e.shiftKey) {
        e.preventDefault();
        const text = e.target.value.trim();
        if (!text) return;
        executeCommand(text);
        e.target.value = "";
      }
    });
    document.querySelectorAll(".sample-chip").forEach(chip => {
      chip.addEventListener("click", () => {
        executeCommand(chip.textContent);
      });
    });
    document.getElementById("btnStartSpeech").addEventListener("click", toggleWebSpeech);
  }

  function openScheduleEditor(item) {
    editingScheduleId = item ? item.id : null;
    document.getElementById("scheduleModalTitle").textContent = item ? "编辑日程" : "新建日程";
    document.getElementById("schTitle").value = item ? item.title : "";
    document.getElementById("schDate").value = item ? toDateInputValue(item.startISO) : selectedScheduleDateStr;
    document.getElementById("schStart").value = item ? toTimeStr(item.startISO) : "09:00";
    document.getElementById("schEnd").value = item ? toTimeStr(item.endISO) : "10:00";
    document.getElementById("schRecurrence").value = item ? item.recurrence : "none";
    document.getElementById("schModeOverride").value = item?.reminderModeOverride || "";
    document.getElementById("schLeadOverride").value = item?.leadMinutesOverride ?? "";
    document.getElementById("schSoundOverride").value = item?.soundOverride || "";
    document.getElementById("scheduleModal").classList.remove("hidden");
  }

  function toggleWebSpeech() {
    const isIOSStandalone = /iPhone|iPad|iPod/i.test(navigator.userAgent) && window.navigator.standalone;
    const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
    const btn = document.getElementById("btnStartSpeech");

    if (isIOSStandalone || !SpeechRec) {
      document.getElementById("voiceFeedback").textContent =
        "📱 iPhone 桌面版受苹果系统限制，网页麦克风不可用。\n👉 请直接点上方输入框，按 iPhone 键盘右下角的「🎙️ 听写麦克风」说话（100% 离线），说完点紫色「立即识别并添加到日程」按钮！";
      showToast("请点输入框，用 iPhone 键盘右下角麦克风离线说话", 4500);
      document.getElementById("voiceTextInput").focus();
      return;
    }
    if (isRecognizing) {
      const currentText = document.getElementById("voiceTextInput").value.trim();
      stopWebSpeech();
      if (currentText) {
        executeCommand(currentText);
        document.getElementById("voiceTextInput").value = "";
      }
      return;
    }
    try {
      let started = false;
      speechRecognition = new SpeechRec();
      speechRecognition.lang = "zh-CN";
      speechRecognition.interimResults = true;
      speechRecognition.onstart = () => {
        started = true;
        isRecognizing = true;
        btn.textContent = "⏹ 停止说话并执行";
        btn.classList.add("recording");
      };
      speechRecognition.onresult = event => {
        const transcript = Array.from(event.results).map(r => r[0].transcript).join("");
        document.getElementById("voiceTextInput").value = transcript;
      };
      speechRecognition.onend = () => {
        const text = document.getElementById("voiceTextInput").value.trim();
        stopWebSpeech();
        if (text) {
          executeCommand(text);
          document.getElementById("voiceTextInput").value = "";
        }
      };
      speechRecognition.onerror = () => {
        stopWebSpeech();
        showToast("网页麦克风被系统拦截，请直接点输入框用键盘麦克风说话", 4000);
        document.getElementById("voiceTextInput").focus();
      };
      speechRecognition.start();
      // 3 秒超时兜底，防止 iOS 静默假死
      setTimeout(() => {
        if (!started) {
          stopWebSpeech();
          showToast("当前环境不支持网页录音，请点输入框用 iPhone 键盘麦克风说话", 4500);
          document.getElementById("voiceTextInput").focus();
        }
      }, 3000);
    } catch (_) {
      showToast("请点输入框使用 iPhone 键盘麦克风离线听写");
    }
  }

  function stopWebSpeech() {
    isRecognizing = false;
    const btn = document.getElementById("btnStartSpeech");
    btn.textContent = "🎙 尝试网页直接录音（电脑/Safari 可用）";
    btn.classList.remove("recording");
    if (speechRecognition) {
      try { speechRecognition.stop(); } catch (_) {}
      speechRecognition = null;
    }
  }

  // MARK: - 初始化

  window.addEventListener("DOMContentLoaded", () => {
    checkURLHealthImport();
    bindEvents();
    renderAll();
    document.getElementById("mealTimeInput").value = toTimeStr(new Date());

    // 注册离线 Service Worker
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("./sw.js").catch(() => {});
    }

    // 每 30 秒检查一次本地主动提醒
    setInterval(runProactiveCheck, 30000);
    runProactiveCheck();
  });
})();
