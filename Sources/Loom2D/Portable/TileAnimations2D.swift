import LoomGame

extension LoomGameRules2D {
    var tileMilliseconds: Int {
        Int(exactly: (clock.time * 1000 + 1e-7).rounded(.down)) ?? 0
    }
}

extension LoomGameRules2D.Tilemap {
    struct Track {
        let animation: LoomTileAnimation
        var chunks: [Int: Int] = [:]
    }

    func draws(_ layer: LoomTileLayer) -> Bool {
        layer.visible && layer.opacity > 0 && layer.hasValidExtent && (draw?.contains(layer.name) ?? true)
    }

    mutating func indexAnimations(at time: Int) {
        tracks.removeAll()
        guard map.tilesets.contains(where: { !$0.animations.isEmpty }) else { return }
        frameTime = time
        let layout = layout
        for layer in map.layers where draws(layer) {
            for y in 0..<min(layer.height, map.height) {
                for x in 0..<min(layer.width, map.width) {
                    let gid = layer.gids[y * layer.width + x]
                    if gid != 0 { track(gid, chunk: layout.chunk(ofTile: x, y)) }
                }
            }
        }
    }

    mutating func track(_ gid: UInt32, chunk: Int) {
        let key = gid & LoomTilemap.gidMask
        if tracks[key] == nil {
            guard let (set, local) = map.tileset(for: key), let animation = map.tilesets[set].animations[local], animation.changes else { return }
            tracks[key] = Track(animation: animation)
        }
        tracks[key]?.chunks[chunk, default: 0] += 1
    }

    mutating func untrack(_ gid: UInt32, chunk: Int) {
        let key = gid & LoomTilemap.gidMask
        guard let count = tracks[key]?.chunks[chunk] else { return }
        tracks[key]?.chunks[chunk] = count > 1 ? count - 1 : nil
        if tracks[key]?.chunks.isEmpty == true { tracks[key] = nil }
    }

    mutating func advanceTiles(to time: Int) {
        guard !tracks.isEmpty, time != frameTime else { return }
        for track in tracks.values where track.animation.tile(atMilliseconds: time) != track.animation.tile(atMilliseconds: frameTime) {
            for chunk in track.chunks.keys { changed(chunk: chunk, animation: true) }
        }
        frameTime = time
    }
}

extension LoomTilemap {
    func imageTile(for gid: UInt32, at time: Int) -> (index: Int, local: UInt32)? {
        guard let found = tileset(for: gid) else { return nil }
        let animations = tilesets[found.index].animations
        guard !animations.isEmpty, let animation = animations[found.local] else { return found }
        return (found.index, animation.tile(atMilliseconds: time))
    }
}
