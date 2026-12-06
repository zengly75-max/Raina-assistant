import XCTest
@testable import Raina

final class RainaCoreTests: XCTestCase {
    private var tempDir: URL!
    private var store: LocalDataStore!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        store = LocalDataStore(directory: tempDir)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testLongVoiceSplitsIntoMultipleSchedulesWithInheritedDay() {
        let now = Date()
        let intent = VoiceCommandParser.parse("明天上午9点开项目会，然后下午3点半见客户", referenceDate: now)

        guard case .createSchedules(let items) = intent else {
            return XCTFail("Expected createSchedules intent")
        }

        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items[0].title.contains("开项目会"))
        XCTAssertTrue(items[1].title.contains("见客户"))

        let cal = Calendar.current
        XCTAssertTrue(cal.isDate(items[0].startDate, inSameDayAs: items[1].startDate))
        XCTAssertEqual(cal.component(.hour, from: items[0].startDate), 9)
        XCTAssertEqual(cal.component(.hour, from: items[1].startDate), 15)
        XCTAssertEqual(cal.component(.minute, from: items[1].startDate), 30)
    }

    func testScheduleConflictDetectionAndSuggestion() {
        let manager = ScheduleManager(store: store)
        let base = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600) // 10:00

        let first = ScheduleItem(title: "团队周会", startDate: base, endDate: base.addingTimeInterval(3600))
        manager.addSchedule(first)

        let overlapping = ScheduleItem(title: "牙医预约", startDate: base.addingTimeInterval(1800), endDate: base.addingTimeInterval(5400))
        let conflicts = manager.detectConflicts(for: overlapping)
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.existingItem.title, "团队周会")

        let suggested = manager.suggestNextAvailableStart(after: overlapping.startDate, duration: 3600)
        XCTAssertEqual(suggested, first.endDate)
    }

    func testNutritionCalorieEstimationAnd8HourWindow() {
        let engine = NutritionAndCalorieEngine(store: store)
        let morning = Calendar.current.startOfDay(for: Date()).addingTimeInterval(9 * 3600) // 09:00

        let record = engine.logMeal(mealType: .breakfast, foodDescription: "两个水煮蛋和一杯无糖豆浆", timestamp: morning)
        XCTAssertEqual(record.estimatedCalories, 2 * 75 + 65)

        let deadline = engine.todayPlan().eatingWindowDeadline(windowHours: 8.0)
        XCTAssertEqual(deadline, morning.addingTimeInterval(8 * 3600))

        let stats = engine.weeklyStats()
        XCTAssertEqual(stats.totalCalories, 215)
        XCTAssertEqual(stats.averageDailyCalories, 215)
    }

    func testVoiceSettingUpdates() {
        if case .updateSetting(.weekendLeadMinutes(let mins)) = VoiceCommandParser.parse("把周末默认提前提醒改成25分钟") {
            XCTAssertEqual(mins, 25)
        } else {
            XCTFail("Expected weekendLeadMinutes update")
        }

        if case .updateSetting(.reminderMode(.appleCalendar)) = VoiceCommandParser.parse("把提醒方式改成苹果日历") {
            // ok
        } else {
            XCTFail("Expected appleCalendar reminderMode update")
        }
    }
}
