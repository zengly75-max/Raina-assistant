/* Raina iPhone 全离线主屏幕版核心引擎 v2.0（纯本地存储，绝不上传云端） */
(() => {
  const STORAGE_KEY = "raina_offline_state_v2";
  const LEGACY_KEY = "raina_offline_state_v1";

  const DEFAULT_SETTINGS = {
    defaultReminderMode: "apple_calendar",
    soundEnabled: true,
    selectedSound: "default_chime",
    autoVibrateWhenSilent: true,
    weekdayLeadMinutes: 15,
    weekendLeadMinutes: 30,
    enableScheduleReminder: true,
    enableWakeupMealAsk: true,
    enableEatingWindowReminder: true,
    enableWorkOffShower: true,
    enableDailyReport23PM: true,
    dailyCalorieMin: 1300,
    dailyCalorieMax: 1400,
    eatingWindowHours: 8,
    defaultDurationMinutes: 30,
    showerDelayMinutes: 40
  };

  const MODE_LABELS = {
    app_notification: "App 弹窗通知",
    apple_calendar: "苹果日历通知",
    alarm_timer: "闹钟/计时器提醒"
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
    breakfast: "早餐/首餐",
    lunch: "午餐",
    dinner: "晚餐",
    snack: "加餐/全天"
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

  // MARK: - 本地存储（支持自动迁移 v1 旧数据）

  function loadState() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY) || localStorage.getItem(LEGACY_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        return {
          schedules: parsed.schedules || [],
          sleepRecords: parsed.sleepRecords || [],
          meals: parsed.meals || [],
          nutritionPlans: parsed.nutritionPlans || {},
          workOffRecords: parsed.workOffRecords || {},
          morningGreetedDates: parsed.morningGreetedDates || {},
          workOffSnoozeUntil: parsed.workOffSnoozeUntil || {},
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
      morningGreetedDates: {},
      workOffSnoozeUntil: {},
      settings: { ...DEFAULT_SETTINGS }
    };
  }

  function saveState() {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
    } catch (_) {}
  }

  // MARK: - 日期辅助

  function toDateInputValue(date) {
    const d = new Date(date);
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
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

  function isWeekendDate(date = new Date()) {
    const wd = new Date(date).getDay();
    return wd === 0 || wd === 6;
  }

  function defaultLeadMinutesFor(date) {
    return isWeekendDate(date) ? state.settings.weekendLeadMinutes : state.settings.weekdayLeadMinutes;
  }

  function getTodayKey(date = new Date()) {
    return toDateInputValue(date);
  }

  // MARK: - Web Audio 离线合成音效 + 静音震动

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
        playTone(880, now, 0.25);
        playTone(1174.66, now + 0.14, 0.35);
      } else if (effective === "gentle_bell") {
        playTone(523.25, now, 0.55, "triangle", 0.16);
        playTone(659.25, now + 0.1, 0.55, "triangle", 0.14);
        playTone(783.99, now + 0.2, 0.65, "sine", 0.16);
      } else if (effective === "crisp_marimba") {
        playTone(659.25, now, 0.14);
        playTone(783.99, now + 0.12, 0.14);
        playTone(1046.5, now + 0.24, 0.22);
      } else if (effective === "morning_bird") {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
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

  // MARK: - 统一交互式提醒弹窗（带：即刻执行 + 推迟按键）

  function openActionModal({ title, body, extraHTML = "", buttons = [], customPostpone = null }) {
    document.getElementById("actionModalTitle").textContent = title;
    document.getElementById("actionModalBody").textContent = body;
    const extraEl = document.getElementById("actionModalExtra");
    extraEl.innerHTML = extraHTML;

    if (customPostpone) {
      const box = document.createElement("div");
      box.className = "row-gap";
      box.innerHTML = `
        <input type="number" id="customPostponeMins" min="1" max="360" value="${customPostpone.defaultMinutes || 15}" class="input-box small-num" />
        <span class="item-sub">分钟后</span>
        <button type="button" id="btnCustomPostpone" class="btn-secondary flex-1">⏰ 自定义推迟</button>
      `;
      extraEl.appendChild(box);
      box.querySelector("#btnCustomPostpone").addEventListener("click", () => {
        const mins = Math.max(1, parseInt(box.querySelector("#customPostponeMins").value || "15", 10));
        closeActionModal();
        customPostpone.onPostpone(mins);
      });
    }

    const btnWrap = document.getElementById("actionModalButtons");
    btnWrap.innerHTML = "";
    for (const cfg of buttons) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = cfg.className || "btn-secondary";
      btn.textContent = cfg.label;
      btn.addEventListener("click", () => {
        if (!cfg.keepOpen) closeActionModal();
        if (cfg.onClick) cfg.onClick();
      });
      btnWrap.appendChild(btn);
    }

    document.getElementById("actionReminderModal").classList.remove("hidden");
    playReminderSound();
  }

  function closeActionModal() {
    document.getElementById("actionReminderModal").classList.add("hidden");
  }

  // MARK: - 1. 晨间睡眠问候弹窗 + 每日进食起点确认（每天执行，不分周末）

  function showMorningGreetingModal(force = false) {
    const todayKey = getTodayKey();
    if (!force && state.morningGreetedDates[todayKey]) return;

    const latestSleep = state.sleepRecords[0];
    let greeting = "早安宝贝 ☀️ 新的一天开始啦！昨晚睡得好吗？";
    if (latestSleep) {
      const totalMins = latestSleep.deep + latestSleep.light + latestSleep.rem;
      const hrs = (totalMins / 60).toFixed(1);
      if (totalMins >= 420) {
        greeting = `早安宝贝 ☀️ 看到你昨晚睡了足足 ${hrs} 小时（深睡 ${latestSleep.deep} 分钟），精力充沛的一天开始啦！`;
      } else {
        greeting = `早安宝贝 💛 昨晚只睡了 ${hrs} 小时，稍微有点少哦，今天记得别太累着自己，中午有机会眯一会儿~`;
      }
    }

    const plan = getNutritionPlan(todayKey);
    const defaultTime = plan.plannedFirstMealISO ? toTimeStr(plan.plannedFirstMealISO) : "09:30";

    openActionModal({
      title: "🌤️ 晨间问候 & 今日进食起点",
      body: `${greeting}\n\n今天计划几点吃第一顿饭呢？确认好进食起点，我帮你算好 8 小时进食窗～`,
      extraHTML: `
        <label class="field-row">
          <span>今日进食起点时间</span>
          <input type="time" id="modalFirstMealTime" value="${defaultTime}" class="input-box" />
        </label>
      `,
      customPostpone: {
        defaultMinutes: 20,
        onPostpone: mins => {
          showToast(`好哒，${mins} 分钟后再提醒你确认进食起点~`);
          setTimeout(() => showMorningGreetingModal(true), mins * 60 * 1000);
        }
      },
      buttons: [
        {
          label: "✅ 确认进食起点（即刻安排 8h 窗）",
          className: "btn-primary",
          onClick: () => {
            const val = document.getElementById("modalFirstMealTime")?.value || "09:30";
            const [h, m] = val.split(":").map(Number);
            const d = new Date();
            d.setHours(h, m, 0, 0);
            setPlannedFirstMeal(d);
            state.morningGreetedDates[todayKey] = true;
            saveState();
            renderAll();
            const dl = getEatingWindowDeadline(todayKey);
            showToast(`已设进食起点 ${val}，8小时进食窗截止 ${toTimeStr(dl)}`, 3800);
          }
        },
        {
          label: "先跳过今天",
          className: "chip-btn",
          onClick: () => {
            state.morningGreetedDates[todayKey] = true;
            saveState();
          }
        }
      ]
    });
  }

  // MARK: - 2. 工作日 21:00 起每小时询问下班（周末绝不打扰）

  function showWorkOffAskModal() {
    const todayKey = getTodayKey();
    openActionModal({
      title: "💼 宝贝，下班了吗？",
      body: `已经 ${toTimeStr(new Date())} 啦，今天辛苦了！你现在下班了吗？\n\n如果刚下班，我帮你记下时间、40 分钟后喊你去洗个热水澡，顺便听你说说今天吃了些什么~`,
      buttons: [
        {
          label: "✅ 刚下班了（40分钟后喊我洗澡 + 语音记热量）",
          className: "btn-primary",
          onClick: () => {
            const rec = confirmWorkOff(new Date());
            renderAll();
            showToast(`已记录 ${toTimeStr(rec.workOffISO)} 下班，${toTimeStr(rec.showerISO)} 提醒洗澡`);
            // 紧接着引导语音收录全天热量
            setTimeout(() => promptEveningCalorieVoice(), 400);
          }
        },
        {
          label: "⏳ 还没下班，1 小时后再问我",
          className: "btn-secondary",
          onClick: () => {
            state.workOffSnoozeUntil[todayKey] = Date.now() + 60 * 60 * 1000;
            saveState();
            showToast("辛苦了宝贝，记得喝口水，1 小时后我再来问你~", 3500);
          }
        }
      ]
    });
  }

  function promptEveningCalorieVoice() {
    openActionModal({
      title: "🥗 下班啦，收录一下今天的热量吧",
      body: `我们的目标是每天 ${state.settings.dailyCalorieMin}-${state.settings.dailyCalorieMax} 大卡。\n只需大概说说今天吃了什么，我帮你估算记录，方便明天轻松微调饮食～`,
      buttons: [
        {
          label: "🎙️ 立刻语音说说今天吃了什么",
          className: "btn-primary",
          onClick: () => openVoiceSheet("下班啦！直接点下面输入框，用键盘麦克风告诉我今天大概吃了什么（如：今天吃了鸡蛋、鸡胸肉沙拉和一杯拿铁）")
        },
        {
          label: "⏰ 推迟 20 分钟再记",
          className: "btn-secondary",
          onClick: () => {
            showToast("好哒，20 分钟后再提醒你记热量~");
            setTimeout(() => promptEveningCalorieVoice(), 20 * 60 * 1000);
          }
        },
        {
          label: "今天已经记好啦",
          className: "chip-btn"
        }
      ]
    });
  }

  // MARK: - 3. 男友口吻晚报 + 洗澡提醒弹窗（带总结 + 情绪价值 + 明日饮食建议）

  function getNextDayDietAdvice(intake) {
    const minC = state.settings.dailyCalorieMin;
    const maxC = state.settings.dailyCalorieMax;
    if (intake === 0) {
      return `今天还没记录饮食哦，下班后语音跟我说说吃了什么，我帮你估算一下是否在 ${minC}-${maxC} 大卡区间内~`;
    }
    if (intake < minC) {
      return `今天大概摄入 ${intake} 大卡，比 ${minC}-${maxC} 大卡稍微少了点哦，心疼你饿着，明天记得多补点优质蛋白和一口好碳水！`;
    }
    if (intake <= maxC) {
      return `今天大概摄入 ${intake} 大卡，稳稳落在 ${minC}-${maxC} 大卡黄金区间，宝贝你也太自律了吧！明天继续保持这个舒服的节奏就好～`;
    }
    const over = intake - maxC;
    return `今天大概摄入 ${intake} 大卡，比 ${maxC} 多了一点点（+${over} 大卡），开心吃顿好的完全没关系！明天早餐清淡点、晚餐少两口主食就轻松平衡回来啦～`;
  }

  function generateBoyfriendEveningReport() {
    const today = new Date();
    const items = getSchedulesForDate(today);
    const done = items.filter(i => i.completed).length;
    const intake = getDayCalories(today);
    const advice = getNextDayDietAdvice(intake);
    const workOff = state.workOffRecords[getTodayKey(today)];

    const lines = [];
    lines.push("宝贝，忙碌了一整天辛苦啦 💛");
    if (items.length > 0) {
      lines.push(`📋 今天完成了 ${done}/${items.length} 件安排，${done === items.length ? "每一件都稳稳拿下，你也太棒了吧！" : "没做完的咱放明天，你已经足够努力啦。"}`);
    } else {
      lines.push("📋 今天节奏舒缓，好好照顾自己就是最重要的日程。");
    }
    lines.push(`🥗 ${advice}`);
    if (workOff) {
      lines.push(`🛁 从 ${toTimeStr(workOff.workOffISO)} 下班到现在已经放松一会儿啦，快去洗个热乎乎的澡，把一天的疲惫全冲掉，换上软软的睡衣早点钻被窝，晚安抱抱 🌙`);
    } else {
      lines.push("🛁 快去舒舒服服洗个热水澡吧，洗完早点放下手机钻进被窝，我在本地一直陪着你，晚安 🌙");
    }
    return lines.join("\n\n");
  }

  function showBathAndEveningReportModal() {
    const todayKey = getTodayKey();
    openActionModal({
      title: "🛁 宝贝，该去洗澡啦 · 今日男友风晚报",
      body: generateBoyfriendEveningReport(),
      customPostpone: {
        defaultMinutes: 15,
        onPostpone: mins => {
          if (state.workOffRecords[todayKey]) {
            state.workOffRecords[todayKey].showerISO = new Date(Date.now() + mins * 60000).toISOString();
            saveState();
            renderAll();
          }
          showToast(`好吧再让你放松 ${mins} 分钟，等下准时来催你去洗澡~`, 3500);
          setTimeout(() => showBathAndEveningReportModal(), mins * 60 * 1000);
        }
      },
      buttons: [
        {
          label: "✅ 现在就去洗澡（即刻执行）",
          className: "btn-primary",
          onClick: () => {
            if (state.workOffRecords[todayKey]) {
              state.workOffRecords[todayKey].showerDone = true;
              saveState();
              renderAll();
            }
            showToast("乖～洗完澡吹干头发早点睡哦 💛", 3500);
          }
        }
      ]
    });
  }

  // MARK: - 4. 日程到期提醒弹窗（带即刻执行 + 灵活推迟 10分/30分）

  function showScheduleDueModal(item, leadMinutes) {
    openActionModal({
      title: `⏰ 日程提醒：${item.title}`,
      body: leadMinutes > 0
        ? `距离「${item.title}」还有 ${leadMinutes} 分钟（${toTimeStr(item.startISO)} 开始），准备好了吗？`
        : `「${item.title}」现在开始啦！`,
      customPostpone: {
        defaultMinutes: 15,
        onPostpone: mins => postponeScheduleByMs(item, mins * 60000)
      },
      buttons: [
        {
          label: "✅ 即刻执行（标记已完成）",
          className: "btn-primary",
          onClick: () => {
            item.completed = true;
            saveState();
            renderAll();
            showToast(`太棒了！「${item.title}」已完成`);
          }
        },
        {
          label: "⏰ 快捷推迟 10 分钟",
          className: "btn-secondary",
          onClick: () => postponeScheduleByMs(item, 10 * 60000)
        }
      ]
    });
  }

  function postponeScheduleByMs(item, ms) {
    const dur = new Date(item.endISO).getTime() - new Date(item.startISO).getTime();
    const newStart = new Date(Date.now() + ms);
    item.startISO = newStart.toISOString();
    item.endISO = new Date(newStart.getTime() + dur).toISOString();
    saveState();
    autoSyncToAppleCalendarIfNeeded([item]);
    renderAll();
    showToast(`已将「${item.title}」灵活推迟到 ${toTimeStr(newStart)}`);
  }

  // MARK: - 日程冲突检测、重复展开、苹果日历导出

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
      const probe = { id: "__p__", startISO: new Date(cursor).toISOString(), endISO: new Date(cursor + durationMs).toISOString() };
      const conflicts = detectConflicts(probe);
      if (conflicts.length === 0) return new Date(cursor);
      const latestEnd = Math.max(...conflicts.map(c => new Date(c.endISO).getTime()));
      cursor = Math.max(latestEnd, cursor + 30 * 60000);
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
    const nowMs = Date.now();
    for (const item of items) {
      // 双保险：如果日程距离现在不到默认提前时长，自动改为准点提醒（0分钟），避免提醒时间落在过去而不响
      const minsUntilStart = (new Date(item.startISO).getTime() - nowMs) / 60000;
      const defLead = defaultLeadMinutesFor(item.startISO);
      if (item.leadMinutesOverride === null && minsUntilStart > 0 && minsUntilStart <= defLead) {
        item.leadMinutesOverride = 0;
      }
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
    if (toSync.length > 0) exportSchedulesToAppleCalendar(toSync);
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

    const ics = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Raina//CN", eventsBlock, "END:VCALENDAR"].join("\r\n");
    const blob = new Blob([ics], { type: "text/calendar;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = items.length === 1 ? `${items[0].title}.ics` : `Raina-${items.length}条日程.ics`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1500);
  }

  function openAppleAlarmShortcut(title, dateISO) {
    const payload = encodeURIComponent(`${toTimeStr(dateISO)}|${title}`);
    window.location.href = `shortcuts://run-shortcut?name=RainaSetAlarm&input=text&text=${payload}`;
  }

  // MARK: - 饮食与下班核心函数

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
    return state.meals.filter(m => isSameDay(m.timestampISO, dateObj)).reduce((s, m) => s + m.calories, 0);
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
    return { total, average: recordedDays > 0 ? Math.round(total / recordedDays) : 0, recordedDays, daily };
  }

  function confirmWorkOff(dateObj = new Date()) {
    const key = getTodayKey(dateObj);
    const showerTime = new Date(dateObj.getTime() + state.settings.showerDelayMinutes * 60 * 1000);
    state.workOffRecords[key] = {
      workOffISO: dateObj.toISOString(),
      showerISO: showerTime.toISOString(),
      showerDone: false
    };
    delete state.workOffSnoozeUntil[key];
    saveState();
    return state.workOffRecords[key];
  }

  // MARK: - 语音指令处理

  function executeCommand(rawText) {
    const intent = window.RainaNLU.parseVoiceCommand(rawText, new Date(), state.settings.defaultDurationMinutes || 30);
    let reply = "";

    switch (intent.type) {
      case "create_schedules": {
        const res = addSchedulesWithConflictCheck(intent.items);
        const listDesc = intent.items.map(i => `• ${toDateInputValue(i.startISO)} ${toTimeStr(i.startISO)} ${i.title}`).join("\n");
        reply = res.hasConflict
          ? `检测到时间重叠，请在弹窗中选择调整或保留并行：\n${listDesc}`
          : `✅ 已添加 ${res.added} 条日程：\n${listDesc}`;
        if (!res.hasConflict) { showToast(`✅ 已添加 ${res.added} 条日程`); playReminderSound(); }
        break;
      }
      case "view_schedules": {
        const list = getSchedulesForDate(intent.targetDay);
        selectedScheduleDateStr = toDateInputValue(intent.targetDay);
        reply = list.length === 0 ? "那天暂时没有日程安排~" : "查到以下日程：\n" + list.map(i => `• ${toTimeStr(i.startISO)} ${i.title}`).join("\n");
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
            : new Date(new Date(target.startISO).getTime() + (intent.delayMs || 30 * 60000));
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
          autoSyncToAppleCalendarIfNeeded([target]);
          reply = `✅ 已将「${target.title}」修改到 ${toDateInputValue(intent.newDate)} ${toTimeStr(intent.newDate)}。`;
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
          reply = `🗑️ 已删除日程「${target.title}」。`;
        }
        break;
      }
      case "set_planned_meal": {
        setPlannedFirstMeal(intent.time);
        const deadline = getEatingWindowDeadline(getTodayKey(intent.time));
        reply = `✅ 已设今日进食起点 ${toTimeStr(intent.time)}，${state.settings.eatingWindowHours} 小时进食窗截止到 ${toTimeStr(deadline)}。`;
        break;
      }
      case "log_meal": {
        const rec = logMeal(intent.mealType, intent.foodDescription, intent.time);
        const todayTotal = getDayCalories(intent.time);
        reply = `✅ 已记录：${rec.foodDescription}（约 ${rec.calories} 大卡）。\n今日累计约 ${todayTotal} 大卡。\n💡 ${getNextDayDietAdvice(todayTotal)}`;
        playReminderSound();
        break;
      }
      case "confirm_work_off": {
        const rec = confirmWorkOff(intent.time);
        reply = `💼 辛苦啦宝贝！已记录 ${toTimeStr(rec.workOffISO)} 下班，将在 ${toTimeStr(rec.showerISO)} 弹窗提醒你洗澡并送上晚报～`;
        setTimeout(() => promptEveningCalorieVoice(), 500);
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
        reply = `我听到了：“${rawText}”，可以试试说“五分钟之后提醒我拿外卖”、“推迟10分钟”或“今天吃了鸡胸肉沙拉”。`;
    }

    document.getElementById("voiceFeedback").textContent = reply;
    renderAll();
  }

  function findScheduleByKeyword(kw, fullText = "") {
    const active = state.schedules.filter(s => !s.completed);
    if (active.length === 0) return null;

    const searchPool = `${kw || ""} ${fullText || ""}`.trim();
    if (searchPool) {
      const exact = active.find(s => (kw && s.title.includes(kw)) || searchPool.includes(s.title));
      if (exact) return exact;

      let bestItem = null;
      let bestScore = 0;
      for (const item of active) {
        const title = item.title.replace(/[\s，,。！？]/g, "");
        let score = 0;
        for (let len = Math.min(4, title.length); len >= 2; len--) {
          for (let i = 0; i <= title.length - len; i++) {
            const sub = title.slice(i, i + len);
            if (searchPool.includes(sub)) score = Math.max(score, len);
          }
        }
        if (score > bestScore) { bestScore = score; bestItem = item; }
      }
      if (bestItem && bestScore >= 2) return bestItem;
    }

    const now = Date.now();
    return [...active].sort((a, b) =>
      Math.abs(new Date(a.startISO).getTime() - now) - Math.abs(new Date(b.startISO).getTime() - now)
    )[0];
  }

  // MARK: - 定时主动巡检（需求2、3、5）

  function runProactiveCheck() {
    const now = new Date();
    const todayKey = getTodayKey(now);
    const hour = now.getHours();
    const hhmm = toTimeStr(now);

    // 1. 日程到期弹窗（带即刻执行 + 推迟按键）
    if (state.settings.enableScheduleReminder) {
      for (const item of getSchedulesForDate(now)) {
        if (item.completed) continue;
        const lead = item.leadMinutesOverride ?? defaultLeadMinutesFor(item.startISO);
        const trigger = new Date(new Date(item.startISO).getTime() - lead * 60000);
        const diffSec = (now.getTime() - trigger.getTime()) / 1000;
        const key = `sch-${item.id}-${item.startISO}`;
        if (diffSec >= 0 && diffSec < 90 && !firedReminderKeys.has(key)) {
          firedReminderKeys.add(key);
          showScheduleDueModal(item, lead);
          return;
        }
      }
    }

    // 2. 工作日（周一~周五）21:00 起每小时询问下班；周末不问！
    if (state.settings.enableWorkOffShower && !isWeekendDate(now) && hour >= 21) {
      const workOff = state.workOffRecords[todayKey];
      const snoozeUntil = state.workOffSnoozeUntil[todayKey] || 0;
      const askHourKey = `workoff-ask-${todayKey}-${hour}`;
      if (!workOff && now.getTime() >= snoozeUntil && !firedReminderKeys.has(askHourKey)) {
        firedReminderKeys.add(askHourKey);
        showWorkOffAskModal();
        return;
      }
    }

    // 3. 下班后 40 分钟：弹出男友口吻晚报 + 洗澡提醒
    if (state.settings.enableWorkOffShower) {
      const workOff = state.workOffRecords[todayKey];
      if (workOff && !workOff.showerDone) {
        const diffSec = (now.getTime() - new Date(workOff.showerISO).getTime()) / 1000;
        const key = `shower-${todayKey}-${workOff.showerISO}`;
        if (diffSec >= 0 && diffSec < 90 && !firedReminderKeys.has(key)) {
          firedReminderKeys.add(key);
          showBathAndEveningReportModal();
          return;
        }
      }
    }

    // 4. 8 小时进食窗截止弹窗
    if (state.settings.enableEatingWindowReminder) {
      const deadline = getEatingWindowDeadline(todayKey);
      if (deadline) {
        const diffMin = (deadline.getTime() - now.getTime()) / 60000;
        const endKey = `eat-end-${todayKey}`;
        if (diffMin <= 0 && diffMin > -2 && !firedReminderKeys.has(endKey)) {
          firedReminderKeys.add(endKey);
          openActionModal({
            title: "🍽️ 今日 8 小时进食窗到点啦",
            body: "宝贝，8 小时进食时间窗结束啦，晚上多喝温水，轻盈收尾！",
            buttons: [
              { label: "✅ 好哒，开始轻断食", className: "btn-primary" },
              { label: "⏰ 推迟 30 分钟截止", className: "btn-secondary", onClick: () => showToast("好哒，放宽 30 分钟，别吃太撑哦~") }
            ]
          });
          return;
        }
      }
    }

    // 5. 每日 23:00 晚安总结弹窗（若未通过洗澡晚报看过）
    if (state.settings.enableDailyReport23PM && hhmm === "23:00") {
      const key = `report23-${todayKey}`;
      if (!firedReminderKeys.has(key)) {
        firedReminderKeys.add(key);
        showBathAndEveningReportModal();
      }
    }
  }

  // MARK: - URL 导入苹果健康睡眠 & 苹果快捷指令直通语音（?voice=xxx）

  function checkURLParams() {
    const params = new URLSearchParams(window.location.search);
    let handled = false;

    if (params.has("wake") || params.has("deep")) {
      const todayStr = getTodayKey();
      const rec = {
        id: "sleep-" + Date.now(),
        date: todayStr,
        bedTime: params.get("bed") || "23:30",
        wakeTime: params.get("wake") || toTimeStr(new Date()),
        deep: parseInt(params.get("deep") || "80", 10),
        light: parseInt(params.get("light") || "280", 10),
        rem: parseInt(params.get("rem") || "75", 10)
      };
      state.sleepRecords = [rec, ...state.sleepRecords.filter(r => r.date !== todayStr)];
      delete state.morningGreetedDates[todayStr];
      saveState();
      handled = true;
    }

    const voiceText = params.get("voice");
    if (voiceText && voiceText.trim()) {
      handled = true;
      setTimeout(() => {
        openVoiceSheet(`🎙️ 已收到快捷指令语音：“${voiceText.trim()}”`);
        executeCommand(voiceText.trim());
      }, 250);
    }

    if (handled) {
      history.replaceState({}, "", window.location.pathname);
    }
  }

  function showToast(msg, duration = 2800) {
    const el = document.getElementById("toast");
    el.textContent = msg;
    el.classList.remove("hidden");
    clearTimeout(el._timer);
    el._timer = setTimeout(() => el.classList.add("hidden"), duration);
  }

  function openVoiceSheet(customHint = null) {
    if (customHint) {
      document.getElementById("voiceFeedback").textContent = customHint;
    }
    document.getElementById("voiceModal").classList.remove("hidden");
    setTimeout(() => document.getElementById("voiceTextInput").focus(), 100);
  }

  // MARK: - 渲染界面

  function renderAll() {
    renderToday();
    renderSchedules();
    renderHealthAndDiet();
    renderSettings();
  }

  function renderToday() {
    const today = new Date();
    const todayKey = getTodayKey(today);

    const latestSleep = state.sleepRecords[0];
    document.getElementById("todaySleepMain").textContent = latestSleep
      ? `${((latestSleep.deep + latestSleep.light + latestSleep.rem) / 60).toFixed(1)} 小时`
      : "未录入";
    document.getElementById("todaySleepSub").textContent = latestSleep
      ? `深睡 ${latestSleep.deep}m · 浅睡 ${latestSleep.light}m`
      : "点这里弹出晨间问候";

    const deadline = getEatingWindowDeadline(todayKey);
    const intake = getDayCalories(today);
    document.getElementById("todayEatingMain").textContent = deadline ? `截止 ${toTimeStr(deadline)}` : "未设起点";
    document.getElementById("todayEatingSub").textContent = `今日约 ${intake} / ${state.settings.dailyCalorieMin}-${state.settings.dailyCalorieMax} 大卡`;

    // 周末隐藏；工作日 18:00 前显示“努力搬砖中”，18:00 后改为“下班了吗”
    const workOffCard = document.getElementById("workOffCard");
    if (isWeekendDate(today)) {
      workOffCard.classList.add("hidden");
    } else {
      workOffCard.classList.remove("hidden");
      const curHour = today.getHours();
      const titleEl = document.getElementById("workOffTitle");
      const statusEl = document.getElementById("workOffStatus");
      const btnEl = document.getElementById("btnWorkOffNow");
      const workOff = state.workOffRecords[todayKey];

      if (curHour < 18 && !workOff) {
        titleEl.textContent = "🧱 努力搬砖中";
        statusEl.textContent = "认真工作的宝贝最棒啦，记得多喝温水伸伸懒腰，18 点后再来看下班～";
        btnEl.textContent = "喝水打卡 💧";
        btnEl.dataset.mode = "water";
      } else {
        titleEl.textContent = "💼 辛苦啦，下班了吗？";
        statusEl.textContent = workOff
          ? `已于 ${toTimeStr(workOff.workOffISO)} 下班 · ${toTimeStr(workOff.showerISO)} 洗澡晚报`
          : `21:00 起每小时主动问下班，下班 ${state.settings.showerDelayMinutes} 分钟后喊你洗澡`;
        btnEl.textContent = workOff ? "更新下班" : "我下班了";
        btnEl.dataset.mode = "workoff";
      }
    }

    const items = getSchedulesForDate(today);
    document.getElementById("todayScheduleCount").textContent = `今日日程 (${items.length})`;
    const container = document.getElementById("todayScheduleList");
    container.innerHTML = items.length === 0
      ? `<div class="empty-hint">今天暂无安排，点上方或底部紫色大按钮语音添加吧~</div>`
      : items.map(item => `
          <div class="schedule-mini-row">
            <button class="check-btn ${item.completed ? "done" : ""}" data-toggle-id="${item.id}">${item.completed ? "✓" : ""}</button>
            <div class="mini-info">
              <div class="mini-title ${item.completed ? "strike" : ""}">${escapeHtml(item.title)}</div>
              <div class="mini-sub">${toTimeStr(item.startISO)} - ${toTimeStr(item.endISO)}</div>
            </div>
            <button class="chip-btn" data-postpone-id="${item.id}">+10分</button>
          </div>
        `).join("");

    document.getElementById("dailyReportPreview").textContent = generateBoyfriendEveningReport();
  }

  function renderSchedules() {
    document.getElementById("scheduleDatePicker").value = selectedScheduleDateStr;
    const [y, m, d] = selectedScheduleDateStr.split("-").map(Number);
    const items = getSchedulesForDate(new Date(y, m - 1, d));
    const listEl = document.getElementById("scheduleFullList");

    if (items.length === 0) {
      listEl.innerHTML = `<div class="card empty-hint">当天暂无日程。点右上角「+ 新建」或底部大号语音按钮添加。</div>`;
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
            <button class="chip-btn" data-postpone-id="${item.id}">推迟10分</button>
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

    const sleepEl = document.getElementById("sleepList");
    sleepEl.innerHTML = state.sleepRecords.length === 0
      ? `<div class="empty-hint">暂无睡眠记录，可手动录入或通过苹果快捷指令同步。</div>`
      : state.sleepRecords.slice(0, 5).map(s => `
          <div class="sleep-row">
            <div class="row-between"><strong>${s.date}</strong><span class="accent-text">${((s.deep + s.light + s.rem) / 60).toFixed(1)} 小时</span></div>
            <div class="item-sub">入睡 ${s.bedTime} · 起床 ${s.wakeTime} · 深睡 ${s.deep}m</div>
          </div>
        `).join("");

    const intake = getDayCalories(today);
    const minC = state.settings.dailyCalorieMin;
    const maxC = state.settings.dailyCalorieMax;
    const deadline = getEatingWindowDeadline(todayKey);
    document.getElementById("dietTodayIntake").textContent = `${intake} 大卡`;

    const statusEl = document.getElementById("dietTodayDeficit");
    if (intake === 0) { statusEl.textContent = "待记录"; statusEl.style.color = "#9ca3af"; }
    else if (intake < minC) { statusEl.textContent = `偏低 (-${minC - intake})`; statusEl.style.color = "#fbbf24"; }
    else if (intake <= maxC) { statusEl.textContent = "完美达标 ✨"; statusEl.style.color = "#4ade80"; }
    else { statusEl.textContent = `略超 (+${intake - maxC})`; statusEl.style.color = "#f87171"; }

    document.getElementById("dietWindowDeadline").textContent = deadline ? toTimeStr(deadline) : "确认进食起点后自动计算";
    document.getElementById("dietNextDayAdvice").textContent = `💡 明日饮食微调：${getNextDayDietAdvice(intake)}`;

    const todayMeals = state.meals.filter(m => isSameDay(m.timestampISO, today));
    document.getElementById("todayMealList").innerHTML = todayMeals.length === 0
      ? `<div class="empty-hint">今天还没有记录饮食</div>`
      : todayMeals.map(m => `
          <div class="meal-row">
            <div><span class="pill teal">${MEAL_LABELS[m.mealType]}</span><span>${escapeHtml(m.foodDescription)}</span></div>
            <strong>${m.calories} 大卡</strong>
          </div>
        `).join("");

    const stats = getWeeklyCalorieStats();
    document.getElementById("weekTotalCal").textContent = `${stats.total} 大卡`;
    document.getElementById("weekAvgCal").textContent = `${stats.average} 大卡/天`;
    const maxBar = Math.max(maxC, ...stats.daily.map(d => d.calories), 1);
    document.getElementById("weeklyChart").innerHTML = stats.daily.map(d => {
      const pct = Math.min(100, Math.round((d.calories / maxBar) * 100));
      return `<div class="bar-row"><span class="bar-label">${d.label}</span><div class="bar-track"><div class="bar-fill" style="width:${pct}%"></div></div><span class="bar-val">${d.calories}</span></div>`;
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
    document.getElementById("setCalorieMin").value = s.dailyCalorieMin;
    document.getElementById("setCalorieMax").value = s.dailyCalorieMax;
    document.getElementById("setEatingHours").value = s.eatingWindowHours;
    document.getElementById("setDefaultDuration").value = s.defaultDurationMinutes || 30;
    document.getElementById("setShowerDelay").value = s.showerDelayMinutes;
    document.getElementById("setEnableSchedule").checked = s.enableScheduleReminder;
    document.getElementById("setEnableWakeup").checked = s.enableWakeupMealAsk;
    document.getElementById("setEnableEating").checked = s.enableEatingWindowReminder;
    document.getElementById("setEnableShower").checked = s.enableWorkOffShower;
    document.getElementById("setEnableReport23").checked = s.enableDailyReport23PM;
  }

  function escapeHtml(str) {
    return String(str).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }

  // MARK: - 事件绑定

  function bindEvents() {
    document.querySelectorAll(".tab-btn").forEach(btn => {
      btn.addEventListener("click", () => {
        activeTab = btn.dataset.tab;
        document.querySelectorAll(".tab-btn").forEach(b => b.classList.toggle("active", b === btn));
        document.querySelectorAll(".tab-view").forEach(v => v.classList.toggle("active", v.id === `tab-${activeTab}`));
      });
    });

    // 底部常驻唯一超大语音条
    document.getElementById("fabVoice").addEventListener("click", () => openVoiceSheet());
    document.getElementById("cardMorningTrigger").addEventListener("click", () => showMorningGreetingModal(true));
    document.getElementById("btnPreviewBathReport").addEventListener("click", () => showBathAndEveningReportModal());

    // 列表代理事件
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
        if (item) postponeScheduleByMs(item, 10 * 60000);
        return;
      }
      const icsId = e.target.closest("[data-ics-id]")?.dataset.icsId;
      if (icsId) {
        const item = state.schedules.find(s => s.id === icsId);
        if (item) exportSchedulesToAppleCalendar([item]);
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

    // 18点前喝水打卡 / 18点后下班打卡
    document.getElementById("btnWorkOffNow").addEventListener("click", e => {
      if (e.currentTarget.dataset.mode === "water") {
        playReminderSound();
        showToast("💧 咕咚咕咚！喝水打卡成功，继续元气搬砖~");
        return;
      }
      const rec = confirmWorkOff(new Date());
      renderAll();
      showToast(`已记录 ${toTimeStr(rec.workOffISO)} 下班，${toTimeStr(rec.showerISO)} 提醒洗澡`);
      setTimeout(() => promptEveningCalorieVoice(), 350);
    });

    document.getElementById("scheduleDatePicker").addEventListener("change", e => {
      selectedScheduleDateStr = e.target.value;
      renderSchedules();
    });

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
          saveState(); renderAll(); showToast("日程已更新");
        }
      } else {
        addSchedulesWithConflictCheck([{
          id: "sch-" + Date.now(),
          title, startISO, endISO, recurrence, notes: "", completed: false,
          reminderModeOverride: modeOverride, leadMinutesOverride: leadOverride, soundOverride,
          allowOverlapConfirmed: false
        }]);
      }
      document.getElementById("scheduleModal").classList.add("hidden");
    });

    // 冲突解决按钮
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
    document.getElementById("btnConflictCancel").addEventListener("click", () => showNextConflictModal());

    // 饮食录入
    document.getElementById("mealForm").addEventListener("submit", e => {
      e.preventDefault();
      const type = document.getElementById("mealTypeInput").value;
      const desc = document.getElementById("mealDescInput").value.trim();
      const timeVal = document.getElementById("mealTimeInput").value;
      if (!desc) return;
      const d = new Date();
      if (timeVal) { const [h, m] = timeVal.split(":").map(Number); d.setHours(h, m, 0, 0); }
      const rec = logMeal(type, desc, d);
      document.getElementById("mealDescInput").value = "";
      renderAll();
      showToast(`已记录，约 ${rec.calories} 大卡`);
    });

    // 睡眠录入 -> 自动触发晨间问候弹窗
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
      showMorningGreetingModal(true);
    });

    // 设置项
    const bindSetting = (id, key, parser = v => v) => {
      const el = document.getElementById(id);
      if (!el) return;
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
    bindSetting("setCalorieMin", "dailyCalorieMin", Number);
    bindSetting("setCalorieMax", "dailyCalorieMax", Number);
    bindSetting("setEatingHours", "eatingWindowHours", Number);
    bindSetting("setDefaultDuration", "defaultDurationMinutes", Number);
    bindSetting("setShowerDelay", "showerDelayMinutes", Number);
    bindSetting("setEnableSchedule", "enableScheduleReminder");
    bindSetting("setEnableWakeup", "enableWakeupMealAsk");
    bindSetting("setEnableEating", "enableEatingWindowReminder");
    bindSetting("setEnableShower", "enableWorkOffShower");
    bindSetting("setEnableReport23", "enableDailyReport23PM");

    document.getElementById("btnTestSound").addEventListener("click", () => { playReminderSound(); showToast("已试听当前提示音"); });
    document.getElementById("btnRequestNotifPermission").addEventListener("click", async () => {
      if (!("Notification" in window)) {
        showToast("建议用默认「苹果日历通知」获得系统级准时响铃", 4000);
        return;
      }
      const perm = await Notification.requestPermission();
      showToast(perm === "granted" ? "✅ 弹窗通知已开启！" : "请在 iPhone 设置 → 通知中开启");
    });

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
      if (confirm("确认清空全部本地数据？")) {
        localStorage.removeItem(STORAGE_KEY);
        localStorage.removeItem(LEGACY_KEY);
        state = loadState();
        renderAll();
        showToast("已清空全部本地数据");
      }
    });

    // 语音弹窗事件
    document.getElementById("btnCloseVoiceModal").addEventListener("click", () => {
      stopWebSpeech();
      document.getElementById("voiceModal").classList.add("hidden");
    });
    document.getElementById("btnRunVoiceText").addEventListener("click", () => {
      const input = document.getElementById("voiceTextInput");
      const text = input.value.trim();
      if (!text) {
        showToast("请先点上方输入框，按 iPhone 键盘右下角 🎙️ 麦克风说话", 3500);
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
      chip.addEventListener("click", () => executeCommand(chip.textContent));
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
      showToast("请点上方输入框，按 iPhone 键盘右下角 🎙️ 麦克风离线说话", 4000);
      document.getElementById("voiceTextInput").focus();
      return;
    }
    if (isRecognizing) {
      const t = document.getElementById("voiceTextInput").value.trim();
      stopWebSpeech();
      if (t) { executeCommand(t); document.getElementById("voiceTextInput").value = ""; }
      return;
    }
    try {
      let started = false;
      speechRecognition = new SpeechRec();
      speechRecognition.lang = "zh-CN";
      speechRecognition.interimResults = true;
      speechRecognition.onstart = () => { started = true; isRecognizing = true; btn.textContent = "⏹ 停止说话并执行"; btn.classList.add("recording"); };
      speechRecognition.onresult = ev => { document.getElementById("voiceTextInput").value = Array.from(ev.results).map(r => r[0].transcript).join(""); };
      speechRecognition.onend = () => {
        const t = document.getElementById("voiceTextInput").value.trim();
        stopWebSpeech();
        if (t) { executeCommand(t); document.getElementById("voiceTextInput").value = ""; }
      };
      speechRecognition.onerror = () => { stopWebSpeech(); showToast("请点输入框用键盘麦克风离线说话", 3500); };
      speechRecognition.start();
      setTimeout(() => { if (!started) { stopWebSpeech(); showToast("请点输入框用 iPhone 键盘麦克风说话", 3500); } }, 3000);
    } catch (_) {
      showToast("请点输入框用 iPhone 键盘麦克风说话");
    }
  }

  function stopWebSpeech() {
    isRecognizing = false;
    const btn = document.getElementById("btnStartSpeech");
    btn.textContent = "🎙 尝试网页直接录音（电脑可用）";
    btn.classList.remove("recording");
    if (speechRecognition) { try { speechRecognition.stop(); } catch (_) {} speechRecognition = null; }
  }

  // MARK: - 启动初始化

  window.addEventListener("DOMContentLoaded", () => {
    checkURLParams();
    bindEvents();
    renderAll();
    document.getElementById("mealTimeInput").value = toTimeStr(new Date());

    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("./sw.js").catch(() => {});
    }

    // 每天首次打开（且在 05:00-14:00 之间或刚同步睡眠）自动弹出晨间睡眠问候与进食起点确认
    const h = new Date().getHours();
    if (state.settings.enableWakeupMealAsk && h >= 5 && h <= 14 && !state.morningGreetedDates[getTodayKey()]) {
      setTimeout(() => showMorningGreetingModal(false), 600);
    }

    setInterval(runProactiveCheck, 5000);
    runProactiveCheck();
  });
})();
