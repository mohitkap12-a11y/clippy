import AppKit

/// Short, quiet sounds that confirm a copy was saved. They are synthesized
/// at launch (a few soft sine tones with a gentle fade), so there are no audio
/// files to ship and every sound stays well below a normal alert's loudness.
enum CopySound: String, CaseIterable, Identifiable {
    case chime, droplet, pop, glass, marimba
    var id: String { rawValue }

    var title: String {
        switch self {
        case .chime: return "Ding-dong"
        case .droplet: return "Droplet"
        case .pop: return "Pop"
        case .glass: return "Glass"
        case .marimba: return "Marimba"
        }
    }

    struct Note {
        var start: Double            // seconds
        var frequency: Double        // Hz
        var glideTo: Double? = nil   // Hz, reached after `glideTime`
        var glideTime: Double = 0
        var duration: Double
        var amplitude: Double
        var decay: Double            // exponential time constant, seconds
        var partials: [(ratio: Double, level: Double)]
    }

    var notes: [Note] {
        let bell: [(ratio: Double, level: Double)] = [(1, 1), (2, 0.18), (3, 0.05)]
        let wood: [(ratio: Double, level: Double)] = [(1, 1), (4, 0.08)]
        switch self {
        case .chime:   // E6 then C6, a soft falling third
            return [Note(start: 0, frequency: 1318.51, duration: 0.70, amplitude: 1, decay: 0.22, partials: bell),
                    Note(start: 0.11, frequency: 1046.50, duration: 0.90, amplitude: 0.9, decay: 0.30, partials: bell)]
        case .droplet:
            return [Note(start: 0, frequency: 900, glideTo: 1500, glideTime: 0.07, duration: 0.20,
                         amplitude: 1, decay: 0.055, partials: [(1, 1)])]
        case .pop:
            return [Note(start: 0, frequency: 420, glideTo: 760, glideTime: 0.05, duration: 0.14,
                         amplitude: 1, decay: 0.035, partials: [(1, 1), (2, 0.10)])]
        case .glass:   // B6 with faint bell-like overtones
            return [Note(start: 0, frequency: 1975.53, duration: 0.55, amplitude: 1, decay: 0.13,
                         partials: [(1, 1), (2.76, 0.12), (5.4, 0.04)])]
        case .marimba: // G5 then C6, quick and woody
            return [Note(start: 0, frequency: 783.99, duration: 0.30, amplitude: 1, decay: 0.07, partials: wood),
                    Note(start: 0.075, frequency: 1046.50, duration: 0.35, amplitude: 0.95, decay: 0.09, partials: wood)]
        }
    }

    static let sampleRate = 44_100.0

    /// Mono samples in -0.6...0.6.
    func samples() -> [Float] {
        let sr = Self.sampleRate
        let length = notes.map { $0.start + $0.duration }.max() ?? 0
        var buf = [Double](repeating: 0, count: Int(length * sr))
        for note in notes {
            let s0 = Int(note.start * sr), n = Int(note.duration * sr)
            let attack = 0.004 * sr, fade = 0.012 * sr
            let total = note.partials.reduce(0) { $0 + $1.level }
            var phase = 0.0
            for i in 0..<n where s0 + i < buf.count {
                let t = Double(i) / sr
                var f = note.frequency
                if let to = note.glideTo, note.glideTime > 0 { f *= pow(to / f, min(t / note.glideTime, 1)) }
                phase += 2 * .pi * f / sr
                let env = note.amplitude * exp(-t / note.decay)
                    * min(1, Double(i) / attack) * min(1, Double(n - i) / fade)
                let v = note.partials.reduce(0) { $0 + $1.level * sin(phase * $1.ratio) } / total
                buf[s0 + i] += v * env
            }
        }
        let peak = buf.map(abs).max() ?? 0
        guard peak > 0 else { return [] }
        return buf.map { Float($0 / peak * 0.6) }
    }

    /// 16-bit mono PCM WAV.
    func wavData() -> Data {
        let pcm = samples().map { Int16(max(-1, min(1, $0)) * 32767) }
        let dataSize = UInt32(pcm.count * 2), rate = UInt32(Self.sampleRate)
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put(36 + dataSize)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(dataSize)
        pcm.forEach { put($0) }
        return d
    }
}

/// Plays the chosen copy sound. Sounds are built once and reused.
final class CopySoundPlayer {
    static let shared = CopySoundPlayer()
    private var cache: [CopySound: NSSound] = [:]

    func play(_ sound: CopySound = Prefs.copySound, volume: Float = Prefs.copySoundVolume) {
        let s: NSSound
        if let cached = cache[sound] {
            s = cached
        } else if let made = NSSound(data: sound.wavData()) {
            cache[sound] = made
            s = made
        } else { return }
        s.stop()
        s.volume = max(0, min(1, volume))
        s.play()
    }

    /// Called after a copy from another app is saved.
    func copyRegistered() {
        guard Prefs.copySoundEnabled else { return }
        play()
    }
}
