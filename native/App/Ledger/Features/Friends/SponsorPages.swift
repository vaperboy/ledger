import SwiftUI
import GameCore
import LateGame
import OnlineLogic

struct ProfileLateGameButtons: View {
    var playerID: String
    var name: String
    var companies: [OnlineCompany]
    var isYou: Bool
    @Environment(OnlineSession.self) private var online
    @State private var room: SponsorRoomRead?
    @State private var museum: MuseumListing?

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if let sponsors = room?.sponsors, !sponsors.isEmpty {
                Text("Sponsored by " + sponsors.joined(separator: ", ")).mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("profile-sponsors")
            }
            if !isYou {
                ForEach(companies) { (c: OnlineCompany) in
                    NavigationLink("Sponsor \(c.name)") { SponsorPage(owner: playerID, ownerName: name, company: c) }
                        .buttonStyle(MBSecondaryButtonStyle())
                        .accessibilityIdentifier("profile-sponsor-\(c.id)")
                }
            }
            if museum != nil {
                NavigationLink(isYou ? "See your museum as visitors do" : "Visit the museum") { MuseumVisitPage(owner: playerID) }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("profile-museum")
            }
        }
        .task(id: playerID) {
            room = try? await online.service.sponsorRoom(owner: playerID)
            museum = try? await online.service.visitMuseum(owner: playerID)
        }
    }
}

struct SponsorPage: View {
    var owner: String
    var ownerName: String
    var company: OnlineCompany
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var room: SponsorRoomRead?
    @State private var look: CompanyLookShare?
    @State private var card: SponsorCompanyCard?
    @State private var backdrop: String?
    @State private var choice: Double = 250_000
    @State private var other = false
    @State private var typed = ""
    @State private var requestKey = RequestKey.make()
    @State private var working = false
    @State private var message: String?
    @State private var done = false
    @State private var pending: PendingAction?

    private static let choices: [Double] = [50_000, 250_000, 1_000_000]

    private var amount: Double {
        guard other else { return choice }
        return ((Double(typed.filter(\.isNumber)) ?? 0) * (store.engine?.homeCurrency.rate ?? 1)).rounded()
    }

    var body: some View {
        MBTaskPage(title: "Sponsor") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let backdrop {
                    let worn: PlayerLook = PlayerLook.forBackground(id: backdrop)
                    LinearGradient(colors: [worn.tile, worn.solid], startPoint: .top, endPoint: .bottom)
                        .frame(height: 90)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        .accessibilityHidden(true)
                }
                HStack(spacing: MB.Space.m) {
                    if let look {
                        LogoTile(logoID: look.logo, tradeID: look.trade, hue: look.hue, mark: look.mark, size: 56)
                    } else {
                        MBIconWell(icon: .storefront)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(company.name).mbText(.storyTitle).fixedSize(horizontal: false, vertical: true)
                        Text("\(company.trade) in \(company.city)" + (card.map { ", day \($0.day)" } ?? "")).mbText(.caption, color: MB.inkSoft)
                    }
                }
                HStack(spacing: MB.Space.s) {
                    ForEach(Self.choices, id: \.self) { (v: Double) in
                        BuildChip(title: store.compact(v), selected: !other && choice == v, identifier: "sponsor-amount-\(Int(v))") {
                            choice = v
                            other = false
                        }
                    }
                    BuildChip(title: "Other", selected: other, identifier: "sponsor-amount-other") { other = true }
                }
                if other { MBField(text: $typed, placeholder: "Amount", keyboard: .numberPad, isAmount: true) }
                Text("You give").mbText(.name)
                line(.gift, store.compact(amount) + ", paid once", "Goes straight to \(ownerName)'s company")
                Text("You get").mbText(.name)
                line(.tag, "Your name on their page", "For 30 days")
                MBHairline()
                if let room, room.isNew {
                    line(.star, "\(room.points) helper points", "Because they are new")
                    MBHairline()
                }
                line(.lock, "No shares, no profit, no say", "They run it alone")
                if let room {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        HStack {
                            Text("They can get this month").mbText(.caption, color: MB.inkSoft)
                            Spacer()
                            Text("\(store.compact(max(0, room.limit - room.received))) left of \(store.compact(room.limit))").mbText(.rowFigure)
                        }
                        MBProgressBar(fraction: room.limit > 0 ? room.received / room.limit : 0, height: 7)
                    }
                    .padding(MB.Space.page)
                    .mbCard()
                }
                Button("Sponsor with " + store.compact(amount)) { confirm() }
                    .buttonStyle(MBPrimaryButtonStyle())
                    .disabled(working || !allowed)
                    .accessibilityIdentifier("sponsor-confirm")
                if done { Text("Sent.").mbText(.caption, color: MB.gain) }
                if let message { Text(message).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true) }
                Text("At most \(store.compact(Double(LateTuning.bundled.sponsor.pairMonth))) from you to one player in 30 days.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .mbConfirm($pending)
        .task { await reload() }
        .task {
            card = try? await online.service.sponsorCompanyCard(owner: owner, company: company.id)
            let profile: PlayerProfile? = try? await online.service.profile(id: owner)
            backdrop = ProfileLookCode.decode(profile?.avatarLook)?.worn["backdrop"]
        }
        .task {
            guard let server = online.service as? SupabaseOnlineService else { return }
            look = (try? await server.profileExtras(id: owner))?.looks.first { (l: CompanyLookShare) -> Bool in l.id == company.id }
        }
        .mbPageLook(MBAppLook.city)
    }

    private func line(_ icon: MBIcon, _ title: String, _ detail: String) -> some View {
        MBRow(title: title, subtitle: detail, leading: { MBIconView(icon, size: MB.Icon.l, color: MB.brass) }, trailing: { EmptyView() })
    }

    private var allowed: Bool {
        let rules = LateTuning.bundled.sponsor
        guard let room else { return false }
        return amount >= Double(rules.min) && amount <= min(Double(rules.max), room.pairLeft, room.limit - room.received) && amount <= (store.engine?.state.cash ?? 0)
    }

    private func reload() async {
        do {
            room = try await online.service.sponsorRoom(owner: owner)
        } catch {
            message = (error as? OnlineError)?.errorDescription
        }
    }

    private func confirm() {
        let value: Double = amount
        pending = PendingAction(title: "Sponsor \(company.name)?", message: store.compact(value) + " leaves your cash. It does not come back.",
                                button: "Sponsor", alwaysAsk: true, amount: value, currency: store.engine?.homeCurrency) {
            working = true
            done = false
            Task {
                switch await SponsorActions.give(owner: owner, companyKey: company.id, amount: value, key: requestKey, store: store, online: online) {
                case .success:
                    MBHaptics.play(.sealThud)
                    done = true
                    message = nil
                    requestKey = RequestKey.make()
                case .failure(let error):
                    if error != .timedOut && error != .offline && error != .busy { requestKey = RequestKey.make() }
                    message = error.errorDescription
                }
                await reload()
                working = false
            }
        }
    }
}
