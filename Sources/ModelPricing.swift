import Foundation

struct ModelRate {
    let inputPerMTok: Double
    let outputPerMTok: Double
    let cacheWrite5mPerMTok: Double
    let cacheWrite1hPerMTok: Double
    let cacheReadPerMTok: Double
}

// Looks up per-model token pricing from the bundled ModelPricing.json. Anthropic ships new model
// families faster than a hand-maintained table can track, so this matches by longest known
// prefix and returns nil — never a guess — for anything it doesn't recognize. Callers (UsageStore)
// must fall back to showing token counts without a dollar figure in that case.
enum ModelPricing {
    private static let table: [(prefix: String, rate: ModelRate)] = loadTable()

    private static func loadTable() -> [(prefix: String, rate: ModelRate)] {
        guard let url = Bundle.main.url(forResource: "ModelPricing", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let families = obj["families"] as? [[String: Any]] else { return [] }
        return families.compactMap { f -> (String, ModelRate)? in
            guard let prefix = f["prefix"] as? String,
                  let input = f["input"] as? Double, let output = f["output"] as? Double,
                  let cw5 = f["cacheWrite5m"] as? Double, let cw1h = f["cacheWrite1h"] as? Double,
                  let cr = f["cacheRead"] as? Double else { return nil }
            return (prefix, ModelRate(inputPerMTok: input, outputPerMTok: output,
                                      cacheWrite5mPerMTok: cw5, cacheWrite1hPerMTok: cw1h, cacheReadPerMTok: cr))
        }
    }

    // Longest-prefix match, so a more specific entry ("claude-3-5-sonnet") wins over a shorter one
    // that would otherwise also match ("claude-3"). nil means "no pricing for this model" —
    // legitimate and expected for any model newer than this table's last manual update.
    static func rate(forModel model: String) -> ModelRate? {
        table.filter { model.hasPrefix($0.prefix) }
             .max { $0.prefix.count < $1.prefix.count }?.rate
    }
}
