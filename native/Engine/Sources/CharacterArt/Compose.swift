import Foundation

extension CharacterComposer {
    public func compose(_ recipe: CharacterRecipe) -> Picture? {
        let face = recipe.face
        guard let body = loader.picture(face) else { return nil }
        let who = manifest.entries[face]
        let build = who?.build ?? 1, lift = who?.collar_lift ?? 0
        let cut = who?.cut ?? "m"
        let worn: String? = recipe.outfit.flatMap { manifest.outfitLayer($0, cut: cut) ?? manifest.outfitLayer("outfit.shirt", cut: cut) }
        let hat: String? = recipe.hat.flatMap { Placement.hat(manifest, person: face, hat: $0) != nil && manifest.has($0) ? $0 : nil }
        let hatMatrix: Affine? = hat.flatMap { Placement.hat(manifest, person: face, hat: $0) }
        let hatRule: HatRule? = hat.map { Placement.rule(manifest, hat: $0) }
        let hair: String? = recipe.hair.flatMap { manifest.has($0) ? $0 : nil }
        let brim: [Float]? = hat.flatMap { h in hatMatrix.map { movedBrim(h, $0) } }
        let hairFront: Picture? = hair.flatMap { loader.picture($0) }
        var ceiling = brim
        var tuck: Tuck?
        var maps: WarpMap?
        if let hat, let m = hatMatrix, let rule = hatRule, let hair, let front = hairFront, let line = brim, let fall = rule.fall {
            if rule.onSkull, let top = place(hat, m) {
                let back = loader.picture(hair + ".back")
                let under = underHat(hat: hat, hatAlpha: top.a, hair: hair, front: front.a, back: back?.a)
                maps = under.0
                ceiling = under.1
            } else {
                let back = loader.picture(hair + ".back")
                var both = front
                if let back { for i in 0..<both.a.count { both.a[i] = max(both.a[i], back.a[i]) }; both.box = both.box.union(back.box) }
                let whole = squeeze(both, front: front.a, brim: line, rule: rule).a
                let span = hatSpan(hat, m)
                var top = hairCeiling(line: line, span: span, hair: whole, fall: fall, wide: rule.wide)
                for x in 0..<width {
                    let past = max(span.0 - Double(x), Double(x) - span.1)
                    top[x] -= Float(px(Self.tuckRise)) * smooth(Float(past / px(10)))
                }
                tuck = tuckMaps(hair: whole, ceiling: top, span: span)
                for x in 0..<width {
                    let past = max(span.0 - Double(x), Double(x) - span.1)
                    top[x] -= Float(px(Self.tuckBump)) * smooth(Float(past / px(6)))
                }
                ceiling = top
            }
        }

        func underTheHat(_ layer: Picture?) -> Picture? {
            guard var out = layer else { return nil }
            guard hat != nil, let ceiling, let brim, let rule = hatRule else { return out }
            if let maps {
                out = emerged(out, maps)
            } else {
                out = squeeze(out, front: hairFront?.a ?? out.a, brim: brim, rule: rule)
                if let tuck { out = tucked(out, tuck) }
            }
            let tuckPx = Float(px(Self.hatTuck + 2)), fade = Float(px(4))
            let box = out.box
            if box.isEmpty { return out }
            for y in box.y0..<box.y1 {
                for x in box.x0..<box.x1 {
                    let i = y * width + x
                    out.a[i] *= smooth((Float(y) - ceiling[x] + tuckPx) / fade)
                }
            }
            return out
        }

        var front = underTheHat(hairFront)
        let tuckedIn = hair != nil && (hatRule?.besideHead ?? false)
        let fallen = tuckedIn ? front : nil
        if tuckedIn, var hidden = front {
            hidden.a = [Float](repeating: 0, count: hidden.a.count)
            front = hidden
        }

        var picture = Picture(width: width, height: height)
        let chainShows = !(worn.map { manifest.entries[$0]?.neckwear == false } ?? false)
        let colour = recipe.hairColour
        let mood = recipe.mood.rawValue

        for slot in recipe.slots(manifest) {
            switch slot {
            case "outfit.back":
                if let worn { put(&picture, fitBuild(loader.picture(worn + ".back"), build: build, lift: lift)) }
            case "hat.back":
                if let hat, let m = hatMatrix { put(&picture, place(hat + ".back", m)) }
            case "hair.back":
                if let hair {
                    put(&picture, tintHair(underTheHat(loader.picture(hair + ".back")), colour, shade: CharacterRules.hairBackShade))
                    if tuckedIn { put(&picture, tintHair(fallen, colour, shade: CharacterRules.hairHelmetShade)) }
                }
            case "person":
                var skin = body
                if let worn, let hidden = fitBuild(loader.picture(worn + ".bodymask"), build: build, lift: lift) {
                    for i in 0..<skin.a.count { skin.a[i] *= 1 - hidden.a[i] }
                }
                put(&picture, skin)
                if let front {
                    let from = CharacterRules.chinY - 40, to = CharacterRules.chinY + 10
                    contact(&picture, front.a, front.box, CharacterRules.chinShadow) { y in smooth(Float((canvas(Double(y)) - from) / (to - from))) }
                }
            case "brows":
                if hair != nil, let brows = loader.picture(face + ".brows") { tintBrows(&picture, brows, colour) }
            case "beard":
                guard recipe.beard else { break }
                let named = "beard.trimmed." + mood
                let beard = manifest.has(named) ? named : "beard.trimmed"
                if var stubble = loader.picture(beard + ".shade") {
                    let strength = CharacterRules.beardStubble[colour] ?? 1
                    for i in 0..<stubble.a.count { stubble.a[i] *= strength }
                    put(&picture, stubble)
                }
                if var tone = loader.picture(beard) {
                    let (base, reach) = CharacterRules.beardTone[colour] ?? (0.10, 0.70)
                    for i in 0..<tone.a.count {
                        tone.r[i] = base + reach * tone.r[i]; tone.g[i] = base + reach * tone.g[i]; tone.b[i] = base + reach * tone.b[i]
                    }
                    put(&picture, tintHair(tone, colour, channel: CharacterRules.beardToneChannel[colour] ?? 1), CharacterRules.beardShadow)
                }
            case "neck", "neck.over":
                guard let neck = recipe.neck, chainShows, slot == "neck" || worn != nil,
                      var chain = fitBuild(loader.picture(neck), build: build, lift: lift) else { break }
                if slot == "neck" {
                    let soft = Filters.blur(body.a, width, height, sigma: 0.8 * Float(s), in: chain.box)
                    for i in 0..<chain.a.count { chain.a[i] *= soft[i] }
                    put(&picture, chain, CharacterRules.jewelShadow)
                } else if let worn, let inner = fitBuild(loader.picture(worn + ".inner"), build: build, lift: lift) {
                    for i in 0..<chain.a.count { chain.a[i] *= inner.a[i] }
                    put(&picture, chain, CharacterRules.jewelShadow)
                }
            case "scarf":
                if let scarf = recipe.scarf { put(&picture, place(scarf, Placement.scarf(manifest, person: face)), CharacterRules.scarfShadow) }
            case "mask":
                if let mask = recipe.mask, let m = Placement.mask(manifest, person: face, item: mask) { put(&picture, place(mask, m), CharacterRules.maskShadow) }
            case "mask.over":
                if let mask = recipe.mask, let m = Placement.mask(manifest, person: face, item: mask) {
                    put(&picture, place(mask + ".over", m), CharacterRules.maskShadow)
                }
            case "outfit":
                if let worn { put(&picture, lightCloth(fitBuild(loader.picture(worn), build: build, lift: lift)), CharacterRules.outfitShadow) }
            case "hair":
                guard let hair, !tuckedIn, let strands = front else { break }
                put(&picture, underTheHat(loader.picture(hair + ".shade")))
                contact(&picture, strands.a, strands.box, CharacterRules.hairShadow)
                if let tinted = tintHair(strands, colour) { put(&picture, rooted(tinted, root: strands, under: picture, colour: colour)) }
            case "glasses":
                if let name = recipe.glasses,
                   let pair = glasses(name, face: face, hair: front?.a, skinAlpha: body.a, canvasNow: picture) {
                    put(&picture, pair.arms, CharacterRules.armShadow)
                    put(&picture, pair.frame, CharacterRules.glassesShadow)
                }
            case "hat":
                if let hat, let m = hatMatrix, let rule = hatRule, let top = place(hat, m) {
                    if let shadow = rule.shadow {
                        put(&picture, top, shadow)
                    } else {
                        if shadows, let brim { brimShade(&picture, brim: brim) }
                        put(&picture, top)
                    }
                }
            default:
                break
            }
        }
        if graded { rimAndGrade(&picture) }
        return picture
    }
}
