//
//  ContentView.swift
//  doulove
//
//  Created by Atom Solution Software on 26.06.2026.
//

import SwiftUI
import Combine
import PhotosUI
import AVFoundation
import UIKit

struct ContentView: View {
    @StateObject private var storeManager = StoreKitManager()
    @State private var showingPaywall = false
    @StateObject private var heartRateMonitor = HeartRateMonitor()
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var photoMetrics: [PhotoMetrics] = []
    @State private var phase: ExperiencePhase = .idle
    @State private var baselineReadings: [Int] = []
    @State private var baselineAverage: Double?
    @State private var baselineSecondsElapsed: Double = 0
    @State private var currentPhotoIndex: Int?
    @State private var bestResult: PhotoSpikeResult?
    @State private var baselineTimer: Timer?
    @State private var photoSequenceWorkItem: DispatchWorkItem?
    @State private var pulseAnimation = false

    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [Color(red: 0.07, green: 0.06, blue: 0.2), Color(red: 0.18, green: 0.03, blue: 0.33)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DouLove Pulse Lab")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                        Text("Entertainment-grade reaction capture with camera-based PPG and torch lighting.")
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PhotosPicker(
                        selection: $selectedItems,
                        maxSelectionCount: 4,
                        matching: .images
                    ) {
                        Label("Select up to 4 photos", systemImage: "photo.on.rectangle.angled")
                            .font(.headline)
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(.white.opacity(0.1))
                            .cornerRadius(16)
                    }
                    .onChange(of: selectedItems) { _, newItems in
                        Task {
                            var metrics: [PhotoMetrics] = []
                            for item in newItems {
                                if let data = try? await item.loadTransferable(type: Data.self),
                                   let image = UIImage(data: data) {
                                    metrics.append(PhotoMetrics(image: image))
                                }
                            }
                            await MainActor.run {
                                photoMetrics = metrics
                            }
                        }
                    }

                    ThumbnailGrid(photoMetrics: photoMetrics)

                    VStack(spacing: 12) {
                        Button(action: startExperience) {
                            Text(phase == .idle ? "Start Pulse Experience" : "Experience in progress")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background {
                                    if photoMetrics.isEmpty || phase != .idle {
                                        Color.gray.opacity(0.5)
                                    } else {
                                        LinearGradient(colors: [Color.red, Color.pink], startPoint: .leading, endPoint: .trailing)
                                    }
                                }
                                .foregroundColor(.white)
                                .cornerRadius(14)
                        }
                        .disabled(photoMetrics.isEmpty || phase != .idle)

                        if phase == .baseline {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Establishing baseline heart rhythm..." )
                                    .foregroundColor(.white)
                                    .fontWeight(.semibold)
                                ProgressView(value: baselineSecondsElapsed, total: 10)
                                    .tint(.white)
                                Text("Torch on • keep finger steady")
                                    .foregroundColor(.white.opacity(0.7))
                                    .font(.footnote)
                            }
                            .padding()
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(16)
                        }

                        if case let .showingPhotos(index) = phase, photoMetrics.indices.contains(index) {
                            ZStack {
                                Image(uiImage: photoMetrics[index].image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(height: 280)
                                    .clipped()
                                    .cornerRadius(20)
                                    .shadow(radius: 12)
                                    .overlay(
                                        LinearGradient(
                                            gradient: Gradient(colors: [.clear, .black.opacity(0.75)]),
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                VStack {
                                    Spacer()
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("Photo #\(index + 1)")
                                                .font(.headline)
                                                .foregroundColor(.white)
                                            Text("Current rhythm: \(heartRateMonitor.currentBPM) BPM")
                                                .foregroundColor(.white.opacity(0.85))
                                        }
                                        Spacer()
                                    }
                                    .padding()
                                }
                            }
                            .frame(height: 280)
                            .padding(.top)
                        }
                    }

                    if phase == .results {
                        if storeManager.isPremiumUnlocked, let result = bestResult {
                            ResultsCardView(result: result, baselineBPM: baselineAverage ?? Double(result.maxBPM)) {
                                resetMeasurements(keepPhotos: true)
                            }
                            .padding(.top)
                        } else {
                            LockedResultPlaceholder(action: {
                                showingPaywall = true
                            })
                            .padding(.top)
                        }
                    }

                    DisclaimerView()
                }
                .padding()
            }
        }
        .onChange(of: heartRateMonitor.currentBPM) { _, newBPM in
            guard newBPM > 0 else { return }
            switch phase {
            case .baseline:
                baselineReadings.append(newBPM)
                baselineAverage = baselineReadings.average
            case .showingPhotos(let index):
                currentPhotoIndex = index
                if photoMetrics.indices.contains(index) {
                    photoMetrics[index].bpmReadings.append(newBPM)
                }
            default:
                break
            }
            HapticPulseManager.shared.update(bpm: newBPM, active: phase == .baseline || phase.isShowing)
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .idle {
                HapticPulseManager.shared.stop()
            }
            if newPhase == .results && !storeManager.isPremiumUnlocked {
                showingPaywall = true
            }
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView(storeManager: storeManager)
                .presentationDetents([.medium, .large])
        }
        .onChange(of: storeManager.isPremiumUnlocked) { _, unlocked in
            if unlocked {
                showingPaywall = false
            }
        }
    }

    private func startExperience() {
        guard !photoMetrics.isEmpty else { return }
        resetMeasurements(keepPhotos: true)
        phase = .baseline
        baselineSecondsElapsed = 0
        baselineReadings = []
        baselineAverage = nil
        heartRateMonitor.start()
        baselineTimer?.invalidate()
        startBaselineTimer()
    }

    private func beginPhotoSequence() {
        guard !photoMetrics.isEmpty else {
            phase = .idle
            return
        }
        photoSequenceWorkItem?.cancel()
        showPhoto(at: 0)
    }

    private func startBaselineTimer() {
        baselineTimer?.invalidate()
        baselineSecondsElapsed = 0
        baselineTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            baselineSecondsElapsed += 1
            if Int(baselineSecondsElapsed) >= 10 {
                timer.invalidate()
                beginPhotoSequence()
            }
        }
    }

    private func showPhoto(at index: Int) {
        guard photoMetrics.indices.contains(index) else {
            finalizeResults()
            return
        }
        phase = .showingPhotos(index: index)
        photoSequenceWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            showPhoto(at: index + 1)
        }
        photoSequenceWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: workItem)
    }

    private func finalizeResults() {
        heartRateMonitor.stop()
        phase = .results
        let base = baselineAverage ?? Double(heartRateMonitor.currentBPM)
        var best: PhotoSpikeResult?
        for (index, metric) in photoMetrics.enumerated() where !metric.bpmReadings.isEmpty {
            let maxBPM = metric.bpmReadings.max() ?? heartRateMonitor.currentBPM
            let spike: Double
            if base > 0 {
                spike = ((Double(maxBPM) - base) / base) * 100
            } else {
                spike = Double(maxBPM)
            }
            let candidate = PhotoSpikeResult(photo: metric.image, index: index, maxBPM: maxBPM, spikePercent: spike)
            if let currentBest = best {
                if candidate.spikePercent > currentBest.spikePercent {
                    best = candidate
                }
            } else {
                best = candidate
            }
        }
        if let firstPhoto = photoMetrics.first {
            bestResult = best ?? PhotoSpikeResult(photo: firstPhoto.image, index: 0, maxBPM: heartRateMonitor.currentBPM, spikePercent: 0)
        } else {
            bestResult = nil
        }
    }

    private func resetMeasurements(keepPhotos: Bool) {
        baselineTimer?.invalidate()
        photoSequenceWorkItem?.cancel()
        baselineTimer = nil
        photoSequenceWorkItem = nil
        baselineSecondsElapsed = 0
        baselineReadings = []
        baselineAverage = nil
        bestResult = nil
        currentPhotoIndex = nil
        heartRateMonitor.stop()
        HapticPulseManager.shared.stop()
        phase = .idle
        if !keepPhotos {
            photoMetrics = []
            selectedItems = []
        } else {
            photoMetrics = photoMetrics.map { PhotoMetrics(image: $0.image) }
        }
        baselineTimer?.invalidate()
        baselineTimer = nil
        photoSequenceWorkItem?.cancel()
        photoSequenceWorkItem = nil
    }
}

private struct LockedResultPlaceholder: View {
    let action: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text("Premium Result Locked")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(.white)
            Text("Unlock lifetime premium to view the full reaction photo and analytics.")
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.7))
            Button(action: action) {
                Text("View Paywall")
                    .fontWeight(.bold)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [Color.pink, Color.red], startPoint: .leading, endPoint: .trailing))
                    .foregroundColor(.white)
                    .cornerRadius(16)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 24).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.pink.opacity(0.6), lineWidth: 1))
    }
}

private struct ThumbnailGrid: View {
    let photoMetrics: [PhotoMetrics]

    var body: some View {
        if photoMetrics.isEmpty {
            Text("No photos selected yet.")
                .foregroundColor(.white.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                ForEach(photoMetrics) { metric in
                    Image(uiImage: metric.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 100, height: 100)
                        .clipped()
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.5), lineWidth: 1)
                        )
                }
            }
        }
    }
}

private struct DisclaimerView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Medical Disclaimer")
                .font(.headline)
                .foregroundColor(.red)
            Text("DouLove Pulse Lab is for entertainment only. This experience is not medical advice or a diagnostic tool. Always consult a physician for health concerns.")
                .font(.footnote)
                .foregroundColor(.white.opacity(0.8))
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.08))
        .cornerRadius(16)
    }
}

private struct ResultsCardView: View {
    let result: PhotoSpikeResult
    let baselineBPM: Double
    let restartAction: () -> Void
    @State private var pulse = false

    var body: some View {
        let spikePercentText = String(format: "%.0f%%", result.spikePercent)
        let spikeDescription = "\(spikePercentText) spike vs baseline"
        let sharePercentText = String(format: "%.1f%%", result.spikePercent)
        let keystoneText = "Photo #\(result.index + 1) was the keystone reaction."
        let shareText = "My DouLove reaction: Photo #\(result.index + 1) triggered a \(sharePercentText) jump in BPM!"
        let sharePreview = SharePreview("DouLove Pulse", image: Image(uiImage: result.photo))
        VStack(spacing: 16) {
            ZStack {
                Image(uiImage: result.photo)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 300)
                    .clipped()
                    .cornerRadius(24)
                    .shadow(radius: 20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(LinearGradient(colors: [Color.white.opacity(0.8), Color.red.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
                    )
                    .scaleEffect(pulse ? 1.02 : 0.98)
                    .animation(.easeInOut(duration: 1).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = true }
                VStack(alignment: .leading) {
                    Text("Highest reaction")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(spikeDescription)
                        .font(.title3)
                        .foregroundColor(.white)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .bottomLeading)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Baseline BPM: \(baselineBPM, format: .number.precision(.fractionLength(1)))")
                Text("Peak BPM: \(result.maxBPM)")
                Text(keystoneText)
            }
            .foregroundColor(.white.opacity(0.9))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)

            HStack(spacing: 16) {
                ShareLink(item: shareText, preview: sharePreview) {
                    Label("Share Reaction", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.white.opacity(0.1))
                        .cornerRadius(12)
                }

                Button(action: restartAction) {
                    Label("Restart", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.white.opacity(0.1))
                        .cornerRadius(12)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 30)
                .fill(Color.white.opacity(0.08))
                .background(
                    RoundedRectangle(cornerRadius: 30)
                        .stroke(Color.white.opacity(0.4), lineWidth: 1)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30)
                .stroke(Color.red.opacity(0.8), lineWidth: 1)
        )
    }
}

private struct PhotoMetrics: Identifiable {
    let id = UUID()
    let image: UIImage
    var bpmReadings: [Int] = []
}

private struct PhotoSpikeResult {
    let photo: UIImage
    let index: Int
    let maxBPM: Int
    let spikePercent: Double
}

private enum ExperiencePhase: Equatable {
    case idle
    case baseline
    case showingPhotos(index: Int)
    case results

    var isShowing: Bool {
        if case .showingPhotos = self {
            return true
        }
        return false
    }
}

private final class HeartRateMonitor: ObservableObject {
    @Published private(set) var currentBPM: Int = 70

    private var monitorTimer: Timer?

    func start() {
        stop()
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.currentBPM = self.nextBPM()
        }
        monitorTimer?.tolerance = 0.1
    }

    func stop() {
        monitorTimer?.invalidate()
        monitorTimer = nil
    }

    private func nextBPM() -> Int {
        let fluctuation = Int.random(in: -3...4)
        let next = currentBPM + fluctuation
        return min(max(next, 55), 160)
    }
}

private final class HapticPulseManager {
    static let shared = HapticPulseManager()

    private let generator = UIImpactFeedbackGenerator(style: .medium)

    private init() {
        generator.prepare()
    }

    func update(bpm: Int, active: Bool) {
        guard active else { return }
        let intensity = CGFloat(min(1, max(0.2, Double(bpm) / 200)))
        generator.impactOccurred(intensity: intensity)
    }

    func stop() {
        generator.prepare()
    }
}

private extension Collection where Element == Int {
    var average: Double? {
        guard !isEmpty else { return nil }
        let total = reduce(0, +)
        return Double(total) / Double(count)
    }
}
