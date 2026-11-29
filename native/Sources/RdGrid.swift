import SwiftUI

/// Read-only week grid from days-and-times maps. Same look as the mockup: need = dark pink, free = dashed.
extension Person {
    var hoursMap: [String: (Double, Double)] {
        let m = (card["availability"] as? [String: Any]) ?? (card["scheduleNeed"] as? [String: Any]) ?? [:]
        var o: [String: (Double, Double)] = [:]
        func h(_ s: String?, _ d: Double) -> Double { guard let s = s else { return d }; let p = s.split(separator: ":"); return (Double(p.first ?? "") ?? d) + (p.count > 1 ? (Double(p[1]) ?? 0) / 60 : 0) }
        for d in allDays { if let x = m[d] as? [String: Any] { o[d] = (h(x["from"] as? String, 8), h(x["to"] as? String, 17)) } else if m[d] != nil { o[d] = (8, 17) } }
        return o
    }
}

struct RdWeekGrid: View {
    var need: [String: (Double, Double)]
    var free: [String: (Double, Double)] = [:]
    var strong: Bool = false
    static let ranges: [(Double, Double)] = [(6, 9), (9, 12), (12, 15), (15, 18), (18, 22)]
    static func on(_ m: [String: (Double, Double)], _ d: String, _ i: Int) -> Bool {
        guard let r = m[d] else { return false }
        return r.0 < ranges[i].1 && r.1 > ranges[i].0
    }
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("").frame(width: 78)
                ForEach(RdData.weekdays, id: \.self) { d in Text(d).font(RdF.bold(12)).foregroundColor(RdC.mut).frame(maxWidth: .infinity) }
            }
            ForEach(0..<rdSlots.count, id: \.self) { i in
                HStack(spacing: 4) {
                    Text(rdSlots[i]).font(RdF.body(11)).foregroundColor(RdC.mut).frame(width: 78, alignment: .leading).lineLimit(2)
                    ForEach(RdData.weekdays, id: \.self) { d in
                        let n = RdWeekGrid.on(need, d, i), f = RdWeekGrid.on(free, d, i)
                        RoundedRectangle(cornerRadius: 10).fill(n ? (strong && f ? RdC.ras : (strong ? RdC.blush : RdC.pink)) : RdC.field).frame(height: 34)
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(strong && f && !n ? RdC.sun : Color.clear, style: StrokeStyle(lineWidth: 1.5, dash: [4])))
                    }
                }
            }
        }.padding(.horizontal, 20)
    }
    static func line(_ m: [String: (Double, Double)]) -> String {
        guard !m.isEmpty else { return "" }
        let a = m.values.map { $0.0 }.min() ?? 8, b = m.values.map { $0.1 }.max() ?? 17
        return RdMatch.hourText(a) + " to " + RdMatch.hourText(b)
    }
    static func hours(_ m: [String: (Double, Double)]) -> Double { m.values.reduce(0) { $0 + max(0, $1.1 - $1.0) } }
}

struct RdMoney: View {
    var p: Person
    var body: some View {
        if p.side == "carer", p.rate > 0 { RdChip(text: "$" + String(Int(p.rate)) + " an hour", icon: "rate") }
        else if p.side == "family", p.budgetMax > 0 { RdChip(text: "Up to $" + String(Int(p.budgetMax)) + " an hour", icon: "rate") }
    }
}
