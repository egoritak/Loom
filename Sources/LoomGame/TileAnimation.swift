public struct LoomTileAnimation: Equatable {
    package static let mapFrameLimit = 65_536

    package struct Frame: Equatable {
        package let tile: UInt32
        package let end: Int
    }

    package let frames: [Frame]
    package let changes: Bool
    private let cycle: Int

    package init(count: Int, remaining: inout Int, frame: (Int) throws -> (tile: Int, duration: Int)) throws {
        guard (1...4096).contains(count), count <= remaining else {
            throw LoomTilemapError("animation needs 1...4096 frames and the map at most \(Self.mapFrameLimit)")
        }
        remaining -= count
        var frames: [Frame] = []
        var end = 0
        for i in 0..<count {
            let (tile, duration) = try frame(i)
            guard let id = UInt32(exactly: tile), duration > 0, duration <= Int32.max, end <= Int.max - duration else {
                throw LoomTilemapError("invalid animation frame \(i)")
            }
            end += duration
            frames.append(Frame(tile: id, end: end))
        }
        self.frames = frames
        cycle = end
        changes = frames.contains { $0.tile != frames[0].tile }
    }

    public func tile(atMilliseconds time: Int) -> UInt32 {
        let position = max(0, time) % cycle
        var lower = 0, upper = frames.count - 1
        while lower < upper {
            let mid = (lower + upper) / 2
            if position < frames[mid].end { upper = mid } else { lower = mid + 1 }
        }
        return frames[lower].tile
    }
}

extension LoomTileset {
    package mutating func addAnimation(_ animation: LoomTileAnimation, for id: Int) throws {
        func fits(_ local: UInt32) -> Bool {
            guard Int(local) < tileCount else { return false }
            let rect = sourceRect(local: local)
            return rect.width > 0 && rect.height > 0 &&
                (imageWidth == 0 || rect.x <= imageWidth - rect.width) &&
                (imageHeight == 0 || rect.y <= imageHeight - rect.height)
        }
        guard let local = UInt32(exactly: id), animations[local] == nil, !image.isEmpty, columns > 0,
              tileCount > 0, tileCount <= LoomTilemap.maxCells, Int(firstGid) + tileCount <= Int(LoomTilemap.gidMask) + 1,
              fits(local), animation.frames.allSatisfy({ fits($0.tile) }) else {
            throw LoomTilemapError("invalid atlas or tileid in animation for tile \(id)")
        }
        animations[local] = animation
    }
}
