import SwiftUI
import PhotosUI
import CoreLocation
import FirebaseFirestore

/// Real Australian postcodes and suburbs (bundled list, about 18,000 rows).
enum RdPC {
    struct Row { var pc: String; var loc: String; var state: String; var lat: Double; var lon: Double }
    static let rows: [Row] = {
        guard let u = Bundle.main.url(forResource: "postcodes", withExtension: "json"), let d = try? Data(contentsOf: u),
              let a = try? JSONSerialization.jsonObject(with: d) as? [[Any]] else { return [] }
        return a.compactMap { r in
            guard r.count >= 5, let pc = r[0] as? String, let loc = r[1] as? String, let stt = r[2] as? String else { return nil }
            return Row(pc: pc, loc: loc, state: stt, lat: (r[3] as? NSNumber)?.doubleValue ?? 0, lon: (r[4] as? NSNumber)?.doubleValue ?? 0)
        }
    }()
    static let set: Set<String> = Set(rows.map { $0.pc })
    static func valid(_ pc: String) -> Bool { return set.contains(pc.trimmingCharacters(in: .whitespaces)) }
    static func coord(_ pc: String) -> CLLocationCoordinate2D? {
        let k = pc.trimmingCharacters(in: .whitespaces)
        guard let r = rows.first(where: { $0.pc == k && $0.lat != 0 }) else { return nil }
        return CLLocationCoordinate2D(latitude: r.lat, longitude: r.lon)
    }
    static func label(_ pc: String) -> String {
        let k = pc.trimmingCharacters(in: .whitespaces)
        if let r = rows.first(where: { $0.pc == k }) { return r.pc + " " + r.loc + " " + r.state }
        return pc
    }
    static func search(_ q: String) -> [Row] {
        let t = q.trimmingCharacters(in: .whitespaces).lowercased()
        if t.isEmpty { return [] }
        var out: [Row] = []
        let num = t.first?.isNumber ?? false
        for r in rows {
            if num ? r.pc.hasPrefix(t) : r.loc.lowercased().hasPrefix(t) { out.append(r); if out.count >= 40 { return out } }
        }
        if !num && out.count < 40 { for r in rows where r.loc.lowercased().contains(t) && !r.loc.lowercased().hasPrefix(t) { out.append(r); if out.count >= 40 { break } } }
        return out
    }
}

enum RdCountries {
    static let all: [String] = {
        let en = Locale(identifier: "en_AU")
        let skip: Set<String> = ["EU", "UN", "EZ", "QO", "ZZ", "AC", "CP", "DG", "EA", "IC", "TA", "XA", "XB"]
        var names: [String] = []
        for c in Locale.isoRegionCodes where !skip.contains(c) { if let n = en.localizedString(forRegionCode: c), n != c { names.append(n) } }
        return Array(Set(names)).sorted()
    }()
}

/// A tap field that opens a search list. Postcode: real postcodes and suburbs. Country: every country.
struct RdPlaceField: View {
    enum Kind { case postcode, country }
    var kind: Kind
    @Binding var text: String
    var country: String = "Australia"
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            HStack {
                Text(text.isEmpty ? (kind == .postcode ? "Tap to search postcode or suburb" : "Tap to search country") : (kind == .postcode ? RdPC.label(text) : text))
                    .font(RdF.bold(16)).foregroundColor(text.isEmpty ? RdC.mut : RdC.ink).lineLimit(1)
                Spacer()
                RdIcon(name: "search", size: 20)
            }.padding(.horizontal, 16).frame(height: 56).background(RdC.field).clipShape(RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain).padding(.horizontal, 20)
        .sheet(isPresented: $open) { RdPlaceSheet(kind: kind, text: $text, country: country, close: { open = false }) }
    }
}

struct RdPlaceSheet: View {
    var kind: RdPlaceField.Kind
    @Binding var text: String
    var country: String
    var close: () -> Void
    @State private var q = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kind == .postcode ? "Find your postcode" : "Find your country").font(RdF.title(22)).foregroundColor(RdC.ink)
                Spacer()
                Button("Close") { close() }.font(RdF.bold(15)).foregroundColor(RdC.ras)
            }.padding(.horizontal, 20).padding(.top, 20)
            TextField(kind == .postcode ? "Type a postcode or suburb" : "Type a country", text: $q)
                .font(RdF.body(17)).padding(14).background(RdC.field).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 20)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if kind == .postcode {
                        if country != "Australia" && !q.isEmpty { row("Use " + q) { text = q; close() } }
                        else { ForEach(Array(RdPC.search(q).enumerated()), id: \.offset) { _, r in row(r.pc + " " + r.loc + " " + r.state) { text = r.pc; close() } } }
                    } else {
                        let t = q.lowercased()
                        let list = t.isEmpty ? RdCountries.all : RdCountries.all.filter { $0.lowercased().contains(t) }
                        ForEach(list, id: \.self) { c in row(c) { text = c; close() } }
                    }
                }.padding(.horizontal, 20)
            }
        }.background(Color.white)
    }
    func row(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(RdF.body(17)).foregroundColor(RdC.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12) }
            .buttonStyle(.plain).overlay(Rectangle().fill(RdC.line).frame(height: 1), alignment: .bottom)
    }
}

/// Days and times: tap a day, then choose from and to.
struct RdDaysEditor: View {
    @Binding var avail: [String: [String]]
    static let times: [String] = (5...23).flatMap { h in ["00", "30"].map { String(format: "%02d:%@", h, $0) } }
    static func nice(_ t: String) -> String {
        let p = t.split(separator: ":"); let h = Int(p.first ?? "8") ?? 8
        return String(h % 12 == 0 ? 12 : h % 12) + ":" + (p.count > 1 ? String(p[1]) : "00") + (h < 12 ? "am" : "pm")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Total: " + RdMatch.numText(RdDaysEditor.total(avail)) + " hours per week").font(RdF.bold(15)).foregroundColor(RdC.ras)
            HStack(spacing: 8) {
                quick("Weekdays", 5); quick("Every day", 7)
                Button { avail = [:]; for d in allDays { avail[d] = ["06:00", "22:00"] } } label: { RdChip(text: "Flexible", on: false) }.buttonStyle(.plain)
                Button { avail = [:] } label: { RdChip(text: "Clear", on: false) }.buttonStyle(.plain)
            }
            ForEach(allDays, id: \.self) { d in
                VStack(alignment: .leading, spacing: 6) {
                    Button { if avail[d] == nil { avail[d] = ["08:00", "17:00"] } else { avail.removeValue(forKey: d) } } label: {
                        HStack { Text(d).font(RdF.bold(16)).foregroundColor(avail[d] != nil ? .white : RdC.ink); Spacer()
                            if let v = avail[d] { Text(RdDaysEditor.nice(v[0]) + " to " + RdDaysEditor.nice(v[1])).font(RdF.body(14)).foregroundColor(.white) } else { Text("Off").font(RdF.body(14)).foregroundColor(RdC.mut) } }
                            .padding(.horizontal, 14).frame(height: 44).background(avail[d] != nil ? RdC.ras : RdC.field).clipShape(RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                    if let v = avail[d] {
                        HStack(spacing: 0) {
                            Picker("From", selection: Binding(get: { v[0] }, set: { avail[d] = [$0, v[1]] })) { ForEach(RdDaysEditor.times, id: \.self) { Text(RdDaysEditor.nice($0)).tag($0) } }.pickerStyle(.wheel).frame(maxWidth: .infinity).frame(height: 96).clipped()
                            Text("to").font(RdF.body(14)).foregroundColor(RdC.mut)
                            Picker("To", selection: Binding(get: { v[1] }, set: { avail[d] = [v[0], $0] })) { ForEach(RdDaysEditor.times, id: \.self) { Text(RdDaysEditor.nice($0)).tag($0) } }.pickerStyle(.wheel).frame(maxWidth: .infinity).frame(height: 96).clipped()
                        }.background(RdC.blush.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }.padding(.horizontal, 20)
    }
    func quick(_ t: String, _ n: Int) -> some View {
        Button { avail = [:]; for d in allDays.prefix(n) { avail[d] = ["08:00", "17:00"] } } label: { RdChip(text: t, on: false) }.buttonStyle(.plain)
    }
    static func total(_ a: [String: [String]]) -> Double {
        func h(_ t: String) -> Double { let p = t.split(separator: ":"); return (Double(p.first ?? "0") ?? 0) + (p.count > 1 ? (Double(p[1]) ?? 0) / 60 : 0) }
        return a.values.reduce(0) { $0 + max(0, h($1.count > 1 ? $1[1] : "0") - h($1[0])) }
    }
    static func toCard(_ a: [String: [String]]) -> [String: Any] {
        var o: [String: Any] = [:]; for (d, v) in a where v.count == 2 { o[d] = ["from": v[0], "to": v[1]] }; return o
    }
    static func fromCard(_ c: [String: Any]) -> [String: [String]] {
        let m = (c["availability"] as? [String: Any]) ?? (c["scheduleNeed"] as? [String: Any]) ?? [:]
        var o: [String: [String]] = [:]
        for d in allDays { if let x = m[d] as? [String: Any] { o[d] = [(x["from"] as? String) ?? "08:00", (x["to"] as? String) ?? "17:00"] } else if m[d] != nil { o[d] = ["08:00", "17:00"] } }
        return o
    }
}

/// Setup and profile step: when do you need help / when are you free.
struct RdWhen: View {
    @EnvironmentObject var st: RdStore
    @State private var avail: [String: [String]] = [:]
    @State private var loaded = false
    @State private var money = 40
    @State private var hpw = 0
    @State private var flex = false
    var body: some View {
        let fam = st.isFamily
        RdStepFrame(title: fam ? "When do you need help?" : "When are you free?", step: 6, next: "photosetup", nextLabel: "Next", onNext: { save() }, finish: false) {
            RdMuted(text: "Tap the days, then set the hours. You can change this any time.").padding(.horizontal, 20)
            RdDaysEditor(avail: $avail)
            RdHoursBox(fam: fam, hours: $hpw, flex: $flex)
            RdLabel(title: fam ? "Your budget per hour" : "Your rate per hour", sub: fam ? "The most you can pay. Carers see it." : "What you charge. Families see it.")
            Stepper((fam ? "Up to $" : "$") + String(money), value: $money, in: 15...150).font(RdF.bold(18)).padding(.horizontal, 20)
        }.task { await load() }
    }
    func load() async {
        guard !loaded, let u = RdLive.uid, let p = await Backend.loadProfile(u) else { return }
        avail = RdDaysEditor.fromCard(p.card); loaded = true
        hpw = (p.card["hoursPerWeek"] as? NSNumber)?.intValue ?? 0; flex = (p.card["flexibleTimes"] as? Bool) == true
        let m = st.isFamily ? p.budgetMax : p.rate; money = Int(m > 0 ? m : (st.isFamily ? 45 : 40))
    }
    func save() {
        guard let u = RdLive.uid else { return }
        let key = st.isFamily ? "scheduleNeed" : "availability"
        let v: Any = avail.isEmpty ? FieldValue.delete() : RdDaysEditor.toCard(avail)
        let mk = st.isFamily ? "budgetMax" : "rate"; let mv = Double(money)
        if !st.isFamily { st.rate = money }
        var c: [String: Any] = [key: v, mk: mv]; RdHoursBox.put(&c, hours: hpw, flex: flex)
        Task { try? await Backend.saveProfile(u, card: c) }
    }
}

/// Main photo plus up to 5 more. First is the main one.
struct RdPhotoManager: View {
    @Binding var main: String
    @Binding var gallery: [String]
    var onChange: () -> Void
    @State private var picks: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var msg = ""
    var all: [String] { ([main] + gallery).filter { !$0.isEmpty } }
    var body: some View {
        let keys = all
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Array(keys.enumerated()), id: \.offset) { i, k in
                    ZStack(alignment: .bottom) {
                        RdRemotePhoto(key: k).frame(height: 110).clipped()
                        HStack(spacing: 4) {
                            if i > 0 { Button("Make main") { setMain(i) }.font(RdF.bold(11)).foregroundColor(RdC.ras) }
                            Spacer(minLength: 0)
                            Button("Remove") { remove(i) }.font(RdF.bold(11)).foregroundColor(RdC.ras)
                        }.padding(5).background(Color.white.opacity(0.92))
                    }
                    .overlay(alignment: .topLeading) { if i == 0 { Text("Main").font(RdF.bold(11)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 2).background(RdC.ras).clipShape(Capsule()).padding(5) } }
                    .clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(RdC.line, lineWidth: 2))
                }
                if keys.count < 6 {
                    PhotosPicker(selection: $picks, maxSelectionCount: 6 - keys.count, matching: .images) {
                        ZStack { RoundedRectangle(cornerRadius: 16).strokeBorder(RdC.pink, style: StrokeStyle(lineWidth: 2, dash: [6])); VStack(spacing: 4) { RdIcon(name: "plus", size: 26); Text(busy ? "Saving" : "Add photos").font(RdF.bold(12)).foregroundColor(RdC.ras) } }.frame(height: 110)
                    }
                }
            }
            Text(msg.isEmpty ? "The first photo is your main one. Up to 6. Show your smile or your home, never children's faces." : msg).font(RdF.body(13)).foregroundColor(RdC.mut)
        }.padding(.horizontal, 20)
        .onChange(of: picks) { _, items in
            guard !items.isEmpty else { return }
            Task { await add(items) }
        }
    }
    func add(_ items: [PhotosPickerItem]) async {
        busy = true; msg = ""; var bad = 0
        for it in items {
            if all.count >= 6 { break }
            do { let k = try await Media.uploadSafe(try await Media.load(it), kind: "gallery"); if main.isEmpty { main = k } else { gallery.append(k) } }
            catch { bad += 1 }
        }
        picks = []; busy = false
        if bad > 0 { msg = String(bad) + " photo(s) could not be saved. Try another." }
        onChange()
    }
    func setMain(_ i: Int) { var k = all; let x = k.remove(at: i); k.insert(x, at: 0); main = k[0]; gallery = Array(k.dropFirst()); onChange() }
    func remove(_ i: Int) { var k = all; k.remove(at: i); main = k.first ?? ""; gallery = Array(k.dropFirst()); onChange() }
}

struct RdPhotosStep: View {
    @EnvironmentObject var st: RdStore
    @State private var main = ""
    @State private var gallery: [String] = []
    @State private var loaded = false
    var body: some View {
        RdStepFrame(title: "Add your photos", step: 6, next: "ask", nextLabel: "Next", onNext: nil, finish: false) {
            RdPhotoManager(main: $main, gallery: $gallery, onChange: { save() })
        }.task { await load() }
    }
    func load() async {
        guard !loaded, let u = RdLive.uid, let p = await Backend.loadProfile(u) else { return }
        main = p.photoKey; gallery = p.gallery; loaded = true
    }
    func save() {
        guard let u = RdLive.uid else { return }
        let m = main, g = gallery
        Task { try? await Backend.saveProfile(u, photoKey: m, card: ["gallery": g]); st.photoKey = m }
    }
}

enum RdWeights {
    static let keys = ["avail", "style", "skills", "language", "place", "activities"]
    static let defaults: [String: Double] = ["avail": 25, "style": 20, "skills": 20, "language": 15, "place": 10, "activities": 10]
    static let names: [String: String] = ["avail": "Days and times", "style": "Care style", "skills": "Skills and tasks", "language": "Language", "place": "Distance", "activities": "Activities"]
    static let icons: [String: String] = ["avail": "calendar", "style": "blocks", "skills": "book", "language": "globe", "place": "pin", "activities": "swim"]
    static func normal(_ raw: [String: Any]?) -> [String: Double] {
        var o: [String: Double] = [:]; var t = 0.0
        for k in keys { let v = max(0, (raw?[k] as? NSNumber)?.doubleValue ?? defaults[k] ?? 0); o[k] = v; t += v }
        if t <= 0 { return defaults }
        for k in keys { o[k] = ((o[k] ?? 0) * 100 / t).rounded() }
        let sum = keys.reduce(0.0) { $0 + (o[$1] ?? 0) }
        if let big = keys.max(by: { (o[$0] ?? 0) < (o[$1] ?? 0) }) { o[big] = (o[big] ?? 0) + 100 - sum }
        return o
    }
}

/// Slide what matters most. They always add up to 100 and weight your matches.
struct RdWeightsView: View {
    @EnvironmentObject var s: Session
    @State private var w: [String: Double] = RdWeights.defaults
    @State private var ready = false
    @State private var job: Task<Void, Never>? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How much does each thing matter?").font(.custom("Lexend", size: 20).weight(.bold)).foregroundStyle(Brand.titleColor).padding(.horizontal, 20)
            Text("Slide to say what matters most. They always add up to 100.").font(.custom("Lexend", size: 13)).foregroundStyle(Brand.muted).padding(.horizontal, 20)
            ForEach(RdWeights.keys, id: \.self) { k in
                VStack(alignment: .leading, spacing: 2) {
                    HStack { RdIcon(name: RdWeights.icons[k] ?? "heart", size: 22); Text(RdWeights.names[k] ?? k).font(.custom("Lexend", size: 15).weight(.bold)); Spacer(); Text(String(Int(w[k] ?? 0)) + "%").font(.custom("Lexend", size: 15).weight(.bold)).foregroundColor(RdC.ras) }
                    Slider(value: Binding(get: { w[k] ?? 0 }, set: { set(k, $0) }), in: 0...100, step: 1).tint(RdC.ras)
                }.padding(.horizontal, 20)
            }
        }
        .task { if !ready { w = RdWeights.normal(s.me?.card["weights"] as? [String: Any]); ready = true } }
    }
    func set(_ k: String, _ v: Double) {
        let others = RdWeights.keys.filter { $0 != k }
        let rest = 100 - v
        let so = others.reduce(0.0) { $0 + (w[$1] ?? 0) }
        var t = 0.0
        for x in others { let n = so > 0 ? ((w[x] ?? 0) * rest / so).rounded() : (rest / Double(others.count)).rounded(); w[x] = n; t += n }
        w[k] = v
        let d = 100 - v - t
        if d != 0, let b = others.max(by: { (w[$0] ?? 0) < (w[$1] ?? 0) }) { w[b] = max(0, (w[b] ?? 0) + d) }
        job?.cancel()
        let snap = w
        job = Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            if Task.isCancelled { return }
            if let u = RdLive.uid { try? await Backend.saveProfile(u, card: ["weights": snap]); await s.reload() }
        }
    }
}

/// Exact hours per week (0 = not set) and the flexible tick.
struct RdHoursBox: View {
    var fam: Bool
    @Binding var hours: Int
    @Binding var flex: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("I am flexible with days and times", isOn: $flex).font(RdF.bold(15)).tint(RdC.ras).padding(.horizontal, 20)
            Stepper(hours == 0 ? "Hours per week " + (fam ? "you need" : "you want") + ": not set" : "Hours per week: " + String(hours), value: $hours, in: 0...80).font(RdF.bold(16)).padding(.horizontal, 20)
        }
    }
    static func put(_ card: inout [String: Any], hours: Int, flex: Bool) {
        card["hoursPerWeek"] = hours > 0 ? hours : FieldValue.delete()
        card["flexibleTimes"] = flex ? true : FieldValue.delete()
    }
}
