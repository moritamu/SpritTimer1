//
//  ContentView.swift
//  SpritTimer1
//
//  Created by MsMacM on 2025/12/20.
//

import SwiftUI
import AVFoundation
import AVFAudio

struct ContentView: View {
    // 設定
    @State private var totalSeconds: Int = 300 // 総時間（秒）
    @State private var intervalSeconds: Int = 60 // 通知間隔（秒）
    @State private var useHaptics: Bool = true
    @State private var useSound: Bool = false

    // ランタイム
    @State private var remaining: Int = 180 //ここは.onAppearで表示した時にtotalSecondsになる
    @State private var isRunning: Bool = false
    @State private var lastIntervalMark: Int = 0
    @State private var timer: Timer? = nil

    @State private var finishPlayer: AVAudioPlayer?

    var body: some View {
        VStack(spacing: 24) {
            Text("インターバルタイマー")
                .font(.title)
                .bold()

            // 残り時間表示
            Text(timeString(from: remaining))
                .font(.system(size: 48, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())

            // 進捗バー
            ProgressView(value: progress)
                .tint(.blue)
                .animation(.easeInOut(duration: 0.2), value: progress)


            // 設定コントロール（停止中のみ変更可能）
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("総時間")
                    Spacer()
                    Stepper(value: $totalSeconds, in: 10...3600, step: 10, onEditingChanged: { _ in
                        syncRemainingIfNeeded()
                    }) {
                        Text(timeString(from: totalSeconds))
                            .monospacedDigit()
                    }
                    .disabled(isRunning)
                }

                HStack {
                    Text("通知間隔")
                    Spacer()
                    Stepper(value: $intervalSeconds, in: 5...600, step: 5) {
                        Text("\(intervalSeconds) 秒")
                            .monospacedDigit()
                    }
                    .disabled(isRunning)
                }

                Toggle("バイブ (Haptics)", isOn: $useHaptics)
                Toggle("サウンド", isOn: $useSound)
            }
            .padding()
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            // 操作ボタン
            HStack(spacing: 16) {
                Button(action: startOrPause) {
                    Label(isRunning ? "一時停止" : "開始", systemImage: isRunning ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(role: .destructive, action: reset) {
                    Label("リセット", systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isRunning == false && remaining == totalSeconds)
            }

            Spacer(minLength: 0)
        }
        .padding()
        .onDisappear { invalidateTimer() }
        .onAppear {
            // 初期表示で残り時間を総時間に合わせる
            if !isRunning {
                remaining = totalSeconds
            }
        }
        .onChange(of: isRunning) { _, newValue in
            if newValue { scheduleTimer() } else { invalidateTimer() }
        }
        .onChange(of: totalSeconds) { _, _ in
            if !isRunning { remaining = totalSeconds }
        }
    }

    private var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        let raw = 1.0 - Double(remaining) / Double(totalSeconds)
        return min(max(raw, 0), 1)
    }

    // MARK: - Actions
    private func startOrPause() {
        if isRunning {
            isRunning = false
            finishPlayer?.pause()
        } else {
            if remaining <= 0 { // 終了後の再開はリセット
                remaining = totalSeconds
                lastIntervalMark = 0
            }
            isRunning = true
        }
    }

    private func reset() {
        isRunning = false
        invalidateTimer()
        remaining = totalSeconds
        lastIntervalMark = 0
        finishPlayer?.stop()
        finishPlayer?.currentTime = 0
    }

    private func scheduleTimer() {
        invalidateTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            tick()
        }
        RunLoop.current.add(timer!, forMode: .common)
    }

    private func invalidateTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard isRunning else { return }
        if remaining > 0 {
            remaining -= 1
            handleIntervalIfNeeded()
            if remaining == 0 {
                // 終了通知
                notify(isFinal: true)
                isRunning = false
                invalidateTimer()
            }
        }
    }

    private func handleIntervalIfNeeded() {
        guard intervalSeconds > 0 else { return }
        // 経過時間
        let elapsed = totalSeconds - remaining
        // 直近のインターバル境界を超えたら通知（0は除外）
        let nextMark = (elapsed / intervalSeconds) * intervalSeconds
        if nextMark > 0 && nextMark != lastIntervalMark && elapsed % intervalSeconds == 0 {
            lastIntervalMark = nextMark
            notify(isFinal: false)
        }
    }

    private func notify(isFinal: Bool) {
        if useHaptics { haptic(isFinal: isFinal) }
        if useSound { sound(isFinal: isFinal) }
    }

    // MARK: - Feedback
    private func haptic(isFinal: Bool) {
        #if os(iOS)
        let generator = isFinal ? UINotificationFeedbackGenerator() : UIImpactFeedbackGenerator(style: .medium)
        if let notif = generator as? UINotificationFeedbackGenerator {
            notif.notificationOccurred(.success)
        } else if let impact = generator as? UIImpactFeedbackGenerator {
            impact.impactOccurred()
        }
        #endif
    }

    private func sound(isFinal: Bool) {
        #if os(iOS)
        if isFinal {
            // 終了時はバンドル音源 finish.mp3 を再生
            if finishPlayer == nil {
                if let url = Bundle.main.url(forResource: "finish", withExtension: "mp3") {
                    do {
                        finishPlayer = try AVAudioPlayer(contentsOf: url)
                        finishPlayer?.prepareToPlay()
                    } catch {
                        // フォールバックでシステムサウンド
                        AudioServicesPlaySystemSound(1322)
                    }
                } else {
                    // 音源が見つからない場合はフォールバック
                    AudioServicesPlaySystemSound(1322)
                }
            }
            finishPlayer?.play()
        } else {
            // 途中経過は軽いシステムサウンド
            AudioServicesPlaySystemSound(1104)
        }
        #endif
    }

    // MARK: - Utils
    private func timeString(from seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        else { return String(format: "%d:%02d", m, sec) }
    }

    private func syncRemainingIfNeeded() {
        if !isRunning { remaining = totalSeconds }
    }
}

#Preview {
    ContentView()
}
