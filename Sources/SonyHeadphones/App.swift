import SwiftUI

@main
struct SonyHeadphonesApp: App {
    @StateObject private var phones = Headphones()

    var body: some Scene {
        MenuBarExtra {
            PanelView(phones: phones)
        } label: {
            Image(systemName: "headphones")
            if let b = phones.battery { Text("\(b)%") }
        }
        .menuBarExtraStyle(.window)
    }
}

struct PanelView: View {
    @ObservedObject var phones: Headphones

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("WH-CH720N").font(.headline)
                Spacer()
                if let b = phones.battery {
                    Label("\(b)%", systemImage: phones.charging ? "battery.100.bolt" : "battery.75")
                }
            }
            Text(phones.status).font(.caption).foregroundStyle(.secondary)

            if phones.connected {
                Picker("Noise", selection: Binding(get: { phones.noiseMode },
                                                   set: { phones.noiseMode = $0; phones.applyNoise(announce: true) })) {
                    ForEach(NoiseMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if phones.noiseMode == .ambient {
                    HStack {
                        Text("Level")
                        Slider(value: $phones.ambientLevel, in: 1...20, step: 1) { editing in
                            if !editing { phones.applyNoise() }
                        }
                    }
                    Toggle("Focus on voice", isOn: Binding(get: { phones.focusVoice },
                                                           set: { phones.focusVoice = $0; phones.applyNoise() }))
                }

                Picker("Equalizer", selection: Binding(get: { phones.eq },
                                                       set: { phones.eq = $0; phones.applyEQ() })) {
                    ForEach(EQPreset.allCases) { Text($0.name).tag($0) }
                }

                if !phones.devices.isEmpty {
                    Divider()
                    Text("Devices").font(.subheadline.bold())
                    ForEach(phones.devices) { d in
                        Button { phones.switchPlayback(to: d) } label: { HStack {
                            Text(d.name).foregroundStyle(d.connected ? .primary : .secondary)
                            Spacer()
                            if d.address == phones.playbackAddress {
                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(.blue)
                            }
                            Text(d.connected ? "Connected" : "Paired")
                                .font(.caption).foregroundStyle(.secondary)
                        }.contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .disabled(!d.connected)
                        .help("Make this the playback device")
                        .contextMenu {
                            if d.connected {
                                Button("Disconnect") { phones.setConnected(d, false) }
                            } else {
                                Button("Connect") { phones.setConnected(d, true) }
                            }
                        }
                    }
                }

                HStack {
                    Button("Refresh") { phones.refresh() }
                    Button("Disconnect") { phones.disconnect() }
                    Button("Probe") { phones.probe() }
                }
            } else {
                Button("Connect") { phones.connect() }
            }

            DisclosureGroup("Protocol log", isExpanded: .constant(true)) {
                ScrollView {
                    Text(phones.log.joined(separator: "\n"))
                        .font(.system(.caption2, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 140)
            }

            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .padding()
        .frame(width: 320)
        .onAppear { if !phones.connected { phones.connect() } }
    }
}
