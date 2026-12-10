import Charts
import NestieCore
import SwiftUI

/// Systolic and diastolic over the last 7 or 30 days, with dashed lines at
/// the 140 and 90 "high" thresholds.
struct BloodPressureChart: View {
    let records: [BPRecord]
    let days: Int
    let now: Date

    private struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let value: Int
        let series: String
    }

    private static let systolic = "Systolic"
    private static let diastolic = "Diastolic"

    private var points: [Point] {
        BPTrend.window(records, days: days, now: now).flatMap { record in
            [
                Point(date: record.measuredAt, value: record.systolic, series: Self.systolic),
                Point(date: record.measuredAt, value: record.diastolic, series: Self.diastolic),
            ]
        }
    }

    private var domainStart: Date { BPTrend.windowStart(days: days, now: now) }
    private var domainEnd: Date { Calendar.current.startOfDay(for: now).addingTimeInterval(TimeInterval(24 * 60 * 60)) }

    var body: some View {
        Chart {
            RuleMark(y: .value("High systolic", BPThreshold.highSystolic))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(.red.opacity(0.6))
                .annotation(position: .top, alignment: .leading) {
                    Text("\(BPThreshold.highSystolic)").font(.caption2).foregroundStyle(.secondary)
                }
            RuleMark(y: .value("High diastolic", BPThreshold.highDiastolic))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(.red.opacity(0.6))
                .annotation(position: .top, alignment: .leading) {
                    Text("\(BPThreshold.highDiastolic)").font(.caption2).foregroundStyle(.secondary)
                }
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("mmHg", point.value))
                    .foregroundStyle(by: .value("Reading", point.series))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", point.date), y: .value("mmHg", point.value))
                    .foregroundStyle(by: .value("Reading", point.series))
                    .symbolSize(days <= 7 ? 40 : 18)
            }
        }
        .chartForegroundStyleScale([Self.systolic: Color.accentColor, Self.diastolic: Color.secondary])
        .chartYScale(domain: 40...180)
        .chartXScale(domain: domainStart...domainEnd)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: days <= 7 ? 1 : 7)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: false)
            }
        }
        .frame(height: 200)
        .accessibilityLabel("Blood pressure over the last \(days) days")
        .accessibilityValue(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        guard let summary = BPTrend.summary(records, days: days, now: now) else { return "No readings" }
        return "\(summary.count) readings, average \(summary.averageSystolic) over \(summary.averageDiastolic)"
    }
}
