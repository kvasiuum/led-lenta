import SwiftUI

/// Шапка: «Лента», статус, подключение/питание, превью ленты, яркость
struct DeviceCard: View {
    @EnvironmentObject var ble: LEDController
    @EnvironmentObject var app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Лента").font(.system(size: 28, weight: .semibold)).tracking(-0.56)
                    StatusLine()
                }
                Spacer()
                Button { app.togglePower() } label: {
                    Image(systemName: "power")
                }
                .buttonStyle(RoundIconButtonStyle(size: 54, filled: ble.isConnected && app.powered))
                .accessibilityLabel(app.powered ? "Выключить ленту" : "Включить ленту")
                .sensoryFeedback(.impact(weight: .medium), trigger: app.powered)
                .contextMenu {
                    Button("Сменить ленту", systemImage: "arrow.triangle.2.circlepath") { ble.connectTapped() }
                }
                .disabled(!ble.isConnected)
                .opacity(ble.isConnected ? 1 : 0.5)
            }

            StripPreview().padding(.top, 20)

            // «Подключить» и «Отключиться» на одном месте — карточка не прыгает
            Group {
                if ble.isConnected {
                    Button("Отключиться") { ble.disconnect() }
                        .buttonStyle(GlassButtonStyle())
                } else {
                    Button { ble.connectTapped() } label: {
                        Text(connectTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(.top, 14)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(app.nowTitle).font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize()
                    Text(app.nowSubtitle).font(.subheadline).foregroundStyle(Web.muted)
                        .lineLimit(1).truncationMode(.tail)
                }
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1).padding(.vertical, 8)
                Toggle("Радуга", isOn: Binding(get: { app.now == .rainbow }, set: { _ in app.toggleRainbow() }))
                    .tint(Web.ok)
                SliderRow(label: "Яркость", value: "\(Int(app.brightness.rounded()))%",
                          v: Binding(get: { app.brightness }, set: { app.setBrightness($0) }),
                          range: 1...100, tint: app.currentRGB.color)
            }
            .padding(.top, 12)
        }
        .card()
        .sheet(isPresented: $ble.showPicker) { DevicePicker() }
    }

    private var connectTitle: String {
        if case .lost = ble.status { return "Переподключить" }
        return "Подключить"
    }
}

struct StatusLine: View {
    @EnvironmentObject var ble: LEDController

    var body: some View {
        let (text, color) = info
        HStack(spacing: 6) {
            Circle().fill(color == .green ? Web.ok : (color == .red ? Web.bad : Web.faint)).frame(width: 7, height: 7)
            Text(text).font(.footnote).foregroundStyle(color == .red ? Web.bad : (color == .green ? Color.white : Web.muted))
        }
        .animation(.easeOut(duration: 0.2), value: text)
    }

    private var info: (String, Color) {
        switch ble.status {
        case .idle: return ("Не подключено", .gray)
        case .bluetoothOff: return ("Bluetooth выключен", .red)
        case .unauthorized: return ("Нет доступа к Bluetooth", .red)
        case .unsupported: return ("Bluetooth недоступен", .red)
        case .searching: return ("Ищу ленту…", .gray)
        case .connecting: return ("Подключаюсь…", .gray)
        case .connected(let name): return (name, .green)
        case .reconnecting(let n): return ("Переподключаюсь… (\(n))", .gray)
        case .lost: return ("Соединение потеряно", .red)
        case .failed(let m): return (m, .red)
        }
    }
}

/// 24 светодиода: что лента показывает сейчас
struct StripPreview: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var live: LiveLight

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { i in
                let (c, l) = dot(i)
                Circle()
                    .fill(c)
                    .frame(width: 8, height: 8)
                    .opacity(app.now == .off ? 1 : 0.25 + l * 0.75)
                    .shadow(color: app.now == .off ? .clear : c.opacity(0.9), radius: 3 + l * 6)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private func dot(_ i: Int) -> (Color, Double) {
        switch app.now {
        case .off: return (Color(red: 0.15, green: 0.16, blue: 0.18), 0)
        case .fx: return (Color(hue: Double(i) / 24, saturation: 0.85, brightness: 1), 1)
        case .rainbow: return (live.rgb.color, 1)
        case .music: return (live.rgb.color, live.level)
        case .color: return (app.currentRGB.color, 1)
        }
    }
}

/// Поиск ленты: список найденных устройств и подсказки
struct DevicePicker: View {
    @EnvironmentObject var ble: LEDController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !ble.remembered.isEmpty {
                    Section("Ранее использовались") {
                        ForEach(ble.remembered) { d in
                            Button(d.name) { ble.choose(d.id) }
                        }
                    }
                }
                Section {
                    if ble.found.isEmpty {
                        HStack(spacing: 12) {
                            if ble.scanning { ProgressView() }
                            Text(ble.scanning ? "Ищу ленты рядом…" : "Ничего не нашлось")
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(ble.found.filter { d in !ble.remembered.contains { $0.id == d.id } }) { d in
                        Button { ble.choose(d.id) } label: {
                            HStack {
                                Image(systemName: d.matches ? "lightbulb.led.fill" : "dot.radiowaves.left.and.right")
                                    .foregroundStyle(d.matches ? Color.yellow : Color.secondary)
                                    .frame(width: 28)
                                VStack(alignment: .leading) {
                                    Text(d.name.isEmpty ? "Без имени" : d.name).foregroundStyle(.primary)
                                    Text(signal(d.rssi)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    }
                } header: {
                    Text("Найденные")
                } footer: {
                    Toggle("Показать все устройства", isOn: $ble.showAll).padding(.top, 8)
                }

                Section("Лента не нашлась? Проверь") {
                    Label("Родное приложение ленты и nRF Connect полностью закрыты (смахни вверх): лента держит одно подключение.", systemImage: "1.circle")
                    Label("Ноутбук отключён от ленты или его Bluetooth выключен.", systemImage: "2.circle")
                    Label("Настройки → Лента → Bluetooth включён.", systemImage: "3.circle")
                    Label("Вынь контроллер из розетки на 5 секунд и вставь обратно.", systemImage: "4.circle")
                }
                .font(.subheadline)
            }
            .navigationTitle("Подключить ленту")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { ble.stopScan(); dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if ble.scanning { ProgressView() }
                    else { Button("Искать") { ble.connectTapped() } }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }

    private func signal(_ rssi: Int) -> String {
        let q = rssi > -60 ? "отличный" : rssi > -75 ? "хороший" : rssi > -88 ? "слабый" : "очень слабый"
        return "Сигнал \(q) · \(rssi) дБм"
    }
}
