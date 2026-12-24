extension LoomTilemapPicture {
    public struct Part: Equatable {
        let chunk: Int
        let area: LoomPixelRect
        let width: Int
        let height: Int

        public init(chunk: Int, area: LoomPixelRect, width: Int, height: Int) {
            (self.chunk, self.area, self.width, self.height) = (chunk, area, width, height)
        }
    }

    public final class Frames<Image> {
        private var parts: [Part] = []
        private var edit = 0
        private var loaded = 0
        private var shown: Int?
        private var target: Int?
        private var indices: [Int] = []
        private var images: [Image] = []
        private let pixelLimit = 8 << 20
        private var pixels = 0
        private var cached: [(time: Int, indices: [Int], images: [Image], pixels: Int)] = []

        public init() {}

        private var canDefer: Bool {
            pixels > 0 && cached.count < 8 && cached.reduce(pixels, { $0 + $1.pixels }) <= pixelLimit
        }

        private func cacheCost() -> Int {
            guard indices.count > chunkDrawsPerFrame else { return 0 }
            var pixels = 0
            for index in indices {
                let part = parts[index]
                guard part.width > 0, part.height > 0, part.height <= (pixelLimit - pixels) / part.width else { return 0 }
                pixels += part.width * part.height
            }
            return pixels
        }

        private func differences(_ map: LoomTilemapPicture, since time: Int) -> [Int] {
            guard time != map.frameTime else { return [] }
            var changed: Set<Int> = []
            for track in map.tracks.values where track.animation.tile(atMilliseconds: time) != track.animation.tile(atMilliseconds: map.frameTime) {
                changed.formUnion(track.chunks.keys)
            }
            return changed.isEmpty ? [] : parts.indices.filter { changed.contains(parts[$0].chunk) }
        }

        private func remember(_ time: Int) {
            guard pixels > 0 else { return }
            while !canDefer { cached.removeFirst() }
            cached.append((time, indices, images, pixels))
            images = []
        }

        private func publish(_ time: Int, current: Bool, exchange: (Int, Image, Bool) -> Image) {
            for (offset, index) in indices.enumerated() {
                images[offset] = exchange(index, images[offset], current)
            }
            if pixels > 0, let shown { remember(shown) } else { images.removeAll() }
            shown = time
        }

        public func update(_ map: LoomTilemapPicture, parts: [Part], loaded: Int, immediate: Bool = false,
                           stale: (Int) -> Bool, render: (LoomTilemapPicture, Int) -> Image, exchange: (Int, Image, Bool) -> Image) -> Bool {
            if edit != map.edit || self.loaded != loaded || self.parts != parts || immediate {
                (edit, self.loaded, self.parts) = (map.edit, loaded, parts)
                shown = nil
                target = nil
                cached.removeAll()
                images.removeAll()
                indices.removeAll()
            }
            if target == nil {
                let work = shown.map { differences(map, since: $0) } ?? parts.indices.filter(stale)
                guard !work.isEmpty else {
                    shown = map.frameTime
                    return true
                }
                indices = work
                pixels = cacheCost()
                if let hit = cached.lastIndex(where: { $0.indices == work && differences(map, since: $0.time).isEmpty }) {
                    images = cached.remove(at: hit).images
                    publish(map.frameTime, current: true, exchange: exchange)
                    return true
                }
                target = map.frameTime
            }
            var snapshot = map
            snapshot.frameTime = target ?? map.frameTime
            let end = immediate ? indices.count : min(indices.count, images.count + chunkDrawsPerFrame)
            for offset in images.count..<end { images.append(render(snapshot, indices[offset])) }
            guard images.count == indices.count else { return false }
            target = nil
            let current = differences(map, since: snapshot.frameTime).isEmpty
            if !current, canDefer, let shown, differences(map, since: shown).isEmpty {
                remember(snapshot.frameTime)
                return true
            }
            publish(snapshot.frameTime, current: current, exchange: exchange)
            return current
        }
    }
}
