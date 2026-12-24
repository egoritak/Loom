import LoomGame
import LoomTiledImport
import XCTest

final class TiledAnimationTests: XCTestCase {
    func testFrameIDsStayLocalInEmbeddedAndExternalAtlases() throws {
        let atlas = #"""
        "tilewidth":16,"tileheight":16,"tilecount":936,"columns":36,"image":"shore.png","imagewidth":576,"imageheight":416,
        "tiles":[{"id":37,"animation":[{"tileid":37,"duration":250},{"tileid":46,"duration":250},{"tileid":55,"duration":250},{"tileid":64,"duration":250}]}]
        """#
        func level(_ fields: String) -> String {
            """
            {"width":1,"height":1,"tilewidth":16,"tileheight":16,"tilesets":[{"firstgid":1,"tilecount":16},{"firstgid":17,\(fields)}],
             "layers":[{"type":"tilelayer","data":[54]}]}
            """
        }
        let embedded = try LoomTiled.parse(level(atlas))
        let external = try LoomTiled.parse(level(#""source":"shore.tsj""#), mapPath: "level.tmj", externalTilesets: ["shore.tsj": Data("{\(atlas)}".utf8)])
        XCTAssertEqual(embedded, external)
        let animation = try XCTUnwrap(embedded.tilesets[1].animations[37])
        XCTAssertEqual([0, 249, 250, 501, 999, 1000, 87_600].map { animation.tile(atMilliseconds: $0) }, [37, 37, 46, 55, 64, 37, 55])
    }

    func testAnimatedAtlasesObserveRuntimeLayoutLimitsAtImport() throws {
        func map(_ field: String, _ value: Int) -> String {
            let columns = field == "columns" ? "" : #""columns":2,"#
            return """
            {"width":1,"height":1,"tilewidth":1,"tileheight":1,
             "tilesets":[{"firstgid":1,"image":"atlas",\(columns)"\(field)":\(value),"tilecount":2,
              "tiles":[{"id":0,"animation":[{"tileid":1,"duration":100},{"tileid":0,"duration":100}]}]}]}
            """
        }
        for (name, limit) in [("columns", 4096), ("tilewidth", 1024), ("tileheight", 1024), ("margin", 1024), ("spacing", 1024)] {
            XCTAssertNoThrow(try LoomTiled.parse(map(name, limit)))
            XCTAssertThrowsError(try LoomTiled.parse(map(name, limit * 2))) { error in
                XCTAssertTrue(String(describing: error).contains(name), "\(error)")
            }
        }
    }

    func testRejectsMalformedFramesAndMissingAtlasCells() throws {
        func parse(_ animation: String) throws -> LoomTilemap {
            try LoomTiled.parse("""
            {"width":1,"height":1,"tilewidth":8,"tileheight":8,"tilesets":[
              {"firstgid":1,"image":"lantern","columns":2,"tilecount":3,"imagewidth":16,"imageheight":8,
               "tiles":[{"id":0,"animation":\(animation)}]}]}
            """)
        }
        let valid = #"{"tileid":1,"duration":100}"#
        XCTAssertNoThrow(try parse("[\(valid)]"))
        for bad in ["null", "{}", "[]", "[null]", "[{}]", #"[{"tileid":1}]"#, #"[{"duration":1}]"#] {
            XCTAssertThrowsError(try parse(bad), bad)
        }
        for bad in ["-1", "0.5", "true", "null", #""1""#, "2147483648"] {
            XCTAssertThrowsError(try parse(#"[{"tileid":\#(bad),"duration":100}]"#))
            XCTAssertThrowsError(try parse(#"[{"tileid":0,"duration":\#(bad)}]"#))
        }
        XCTAssertThrowsError(try parse(#"[{"tileid":2,"duration":100}]"#))
        XCTAssertThrowsError(try parse(#"[{"tileid":3,"duration":100}]"#))
        XCTAssertThrowsError(try parse(#"[{"tileid":1,"duration":0}]"#))
        XCTAssertThrowsError(try parse("[" + Array(repeating: valid, count: 4097).joined(separator: ",") + "]"))
    }

    func testRepeatedTilesetsShareOneMapFrameBudget() throws {
        let frames = Array(repeating: #"{"tileid":0,"duration":2147483647}"#, count: 4096).joined(separator: ",")
        let source = #"{"image":"a","columns":1,"tilewidth":1,"tileheight":1,"tilecount":1,"tiles":[{"id":0,"animation":[\#(frames)]}]}"#
        func parse(_ count: Int) throws -> LoomTilemap {
            let entries = (1...count).map { #"{"firstgid":\#($0),"source":"a.tsj"}"# }.joined(separator: ",")
            let level = #"{"width":1,"height":1,"tilewidth":1,"tileheight":1,"tilesets":[\#(entries)]}"#
            return try LoomTiled.parse(level, mapPath: "level.tmj", externalTilesets: ["a.tsj": Data(source.utf8)])
        }
        XCTAssertEqual(try parse(16).tilesets.last?.animations[0]?.tile(atMilliseconds: .max), 0)
        XCTAssertThrowsError(try parse(17))
    }
}
