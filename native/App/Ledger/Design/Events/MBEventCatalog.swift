import Foundation
import Simulation

struct MBEventSpec: Equatable {
    enum Drawn: Equatable {
        case toast, eventCard, decisionCard, moment, alarm, inPlace, sheet, none
    }

    var level: MBEventLevel
    var family: MBEventFamily
    var drawn: Drawn
    var feel: MBFeel?
    var sound: MBSoundCue?
    var painting: String?
    var sizedMoney: Bool
    var layout: MBMomentLayout?
    var seal: String?
    var glyph: MBIcon?
}

enum MBEventCatalog {
    static let paintingIDs: [String] = [
        "moment.founding",
        "moment.sold",
        "moment.listed",
        "moment.million",
        "moment.richlist",
        "moment.awards",
        "moment.firstyear",
        "moment.bankrupt",
        "moment.gameover",
        "moment.exit",
        "moment.launch",
        "moment.trophy",
        "moment.rank",
        "moment.contract",
        "moment.tender",
        "moment.acquire",
        "moment.loan",
        "moment.windfall",
        "moment.levy",
        "moment.fire",
        "moment.cyber",
        "moment.law",
        "moment.debt",
        "moment.rival",
        "moment.storm",
        "moment.economy",
        "moment.board",
        "moment.record",
        "moment.deallost"
    ]

    private static let present: Set<String> = Set(paintingIDs.filter { ArtAsset.exists($0) })

    static func paintingExists(_ id: String) -> Bool {
        present.contains(id)
    }

    private static let libraryFamilies: [MBEventFamily: String] = [
        .decision: "acctfirm_rush barber_loyalty barber_trend barber_walkins g_loyalty g_openday g_share g_sponsor g_survey probe vet_shelter nursery_outdoor carehome_volunteers bookshop_author bikeshop_race phonerepair_parts pub_match",
        .moneyIn: "c_prepay e_gridbonus f_inflow g_refund r_rebate r_surplus rn_prepay",
        .moneyOut: "barber_photo c_passrate c_scope c_wedding cons_clash handy_callback handy_parts mktg_clickfraud mktg_flop p_overrun p_permit staffing_margin tutor_progress v_bigwin v_cheat v_overbook optician_remake printer_typo",
        .personJoins: "g_calmweeks g_course g_idea handy_neighbour staffing_refs",
        .personLeaves: "c_devquit c_stylistLeaves g_poach g_quit g_sick p_noshow staffing_noshow theatre_lead",
        .dealSigned: "acctfirm_referral c_quickwin c_rebook c_referral carclean_fleet cleaning_office cons_proposal d_deposit g_offer g_trial handy_batch l_steadyrun mktg_pitch p_extrawork p_referral photo_season pr_bigcontract pr_preorder rn_enquiries staffing_rush tutor_school v_groupbook webdev_startup photo_rush pharmacy_vaccine optician_brand optician_screens florist_wedding butcher_farm pub_brewer cinema_blockbuster cinema_school recycling_round printer_election",
        .dealLost: "c_clientloss cleaning_cancel cons_cancel mktg_budget pr_cust rn_anchor rn_vacant tutor_cancel",
        .breaks: "c_gear e_dryHole e_outage e_spill f_fraud g_break g_fire g_it g_power g_theft l_accident l_break p_accident p_leak p_scaffold p_shock photo_card pr_algae pr_batch pr_lice pr_machine pr_recall r_return r_robbery r_shoplift r_tradeWarranty r_wasteWeek rn_leak rn_pet rn_vandal v_cold v_injury v_poison v_robbery webdev_outage nursery_bug carehome_flu florist_wilt butcher_recall bookshop_damp jeweller_window bikeshop_recall cinema_projector recycling_fire moving_van solar_leak printer_drum",
        .law: "acctfirm_expense c_acctError c_damage c_dogBite c_labour c_malprac c_patient carclean_scratch chainbreachclaim chainlicreview chainlicwarn cleaning_missing cleaning_product d_zoning f_fsa g_audit g_inspect g_lawsuit l_gig l_gigRule l_hours law_conflict law_deadline law_fee p_defect photo_copyright probe_clear rn_reg v_addict v_aml v_fight v_health v_licence v_noise pharmacy_error vet_complication nursery_allergy carehome_inspection jeweller_suspect phonerepair_data pub_neighbour moving_damage",
        .debt: "chainsuppcash chainsuppnotice chainsuppstop f_default f_fund f_run g_late g_latepay g_supbust p_nopay rn_nopay webdev_lastpay",
        .rival: "c_blackmkt chainpwlong chainpwreply chainpwtruce g_rival r_chain r_priceWar rival_call rival_exit v_churn bookshop_online",
        .weather: "carclean_rain e_dry f_storm g_heat l_clearroads l_ground p_goodweather p_weather pr_storm pr_weather v_sunny butcher_bbq bikeshop_backlog icecream_heat icecream_rain",
        .economy: "acctfirm_software c_market carclean_chem chainbreachpress d_costOver d_market e_curtail e_firmprice e_geo e_price e_tax g_roadwork g_supply l_app l_atc l_backhaul l_freight l_fuel l_port l_toll p_matprice pr_firmprice pr_flour pr_raw pr_subsidy pr_wood r_adCost r_carrier r_evShift r_stockout r_trend v_ota webdev_licence pharmacy_shortage vet_outbreak florist_supplier jeweller_gold phonerepair_launch recycling_price moving_monthend solar_subsidy solar_panels",
        .reward: "c_testimonial cons_reference e_uptime f_trusted g_award g_busyspell g_fakerev g_grant g_influencer g_press g_regular g_review g_viral l_safetyaward p_early pr_yield r_displays r_shoppers rn_reviews tutor_exam v_blogger v_critic v_festival v_fivestar v_regulars law_probono icecream_flavour theatre_review theatre_grant",
        .board: "g_payfreeze g_union",
    ]

    private static let familyByEventID: [String: MBEventFamily] = Dictionary(
        libraryFamilies.flatMap { (family: MBEventFamily, ids: String) -> [(String, MBEventFamily)] in
            ids.split(separator: " ").map { (id: Substring) -> (String, MBEventFamily) in (String(id), family) }
        },
        uniquingKeysWith: { first, _ in first }
    )

    static func family(eventID: String) -> MBEventFamily? {
        familyByEventID[String(eventID.prefix { $0 != "." })]
    }

    static func painting(family: MBEventFamily) -> String {
        switch family {
        case .decision, .board, .personJoins, .personLeaves: return "moment.board"
        case .moneyIn: return "moment.windfall"
        case .moneyOut, .debt: return "moment.debt"
        case .dealSigned: return "moment.contract"
        case .dealLost: return "moment.deallost"
        case .breaks: return "moment.fire"
        case .law: return "moment.law"
        case .rival: return "moment.rival"
        case .weather: return "moment.storm"
        case .economy: return "moment.economy"
        case .reward: return "moment.trophy"
        }
    }

    static func spec(_ row: EventRow) -> MBEventSpec {
        switch row {
        case .decisionCompany:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionPack:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionStrategic:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionMisconduct:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionFollowUp:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionFiller:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: nil, sound: nil, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionAnswered:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .outcomeGood, sound: .outcomeGood, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .decisionExpired:
            return MBEventSpec(level: .card, family: .decision, drawn: .decisionCard, feel: .outcomeBad, sound: .outcomeBad, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .managerHandled:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .playerNotice:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .otherNews:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .moreUpdates:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .lockedNotice:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .returnRecap:
            return MBEventSpec(level: .card, family: .decision, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .calendar)
        case .silent:
            return MBEventSpec(level: .toast, family: .moneyIn, drawn: .none, feel: nil, sound: nil, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .daySales:
            return MBEventSpec(level: .toast, family: .moneyIn, drawn: .none, feel: nil, sound: nil, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .saveError:
            return MBEventSpec(level: .toast, family: .decision, drawn: .sheet, feel: .refuse, sound: .refuse, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .actionRefused:
            return MBEventSpec(level: .toast, family: .decision, drawn: .toast, feel: .refuse, sound: .refuse, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .bigPayment:
            return MBEventSpec(level: .card, family: .moneyIn, drawn: .eventCard, feel: .bigPayment, sound: .till, painting: "moment.windfall", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .goodAutoEvent:
            return MBEventSpec(level: .toast, family: .moneyIn, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .dividendIn:
            return MBEventSpec(level: .toast, family: .moneyIn, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .deferredSaleMoney:
            return MBEventSpec(level: .toast, family: .moneyIn, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .quarterlyResults:
            return MBEventSpec(level: .card, family: .moneyIn, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .exchange)
        case .companySold:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.sold", sizedMoney: false, layout: .sale, seal: "Sold", glyph: nil)
        case .startupExit:
            return MBEventSpec(level: .moment, family: .moneyIn, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.exit", sizedMoney: false, layout: .exit, seal: "Exit", glyph: nil)
        case .fundClosed:
            return MBEventSpec(level: .card, family: .moneyIn, drawn: .eventCard, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .prizeClaimed:
            return MBEventSpec(level: .toast, family: .reward, drawn: .toast, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .badAutoEvent:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .deliveryTrouble:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .contractPenalty:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .toast, feel: nil, sound: nil, painting: nil, sizedMoney: true, layout: nil, seal: nil, glyph: nil)
        case .taxAudit:
            return MBEventSpec(level: .card, family: .law, drawn: .eventCard, feel: .gavel, sound: .gavel, painting: "moment.levy", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .inspectionFine:
            return MBEventSpec(level: .card, family: .law, drawn: .eventCard, feel: .gavel, sound: .gavel, painting: "moment.levy", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .stockLoss:
            return MBEventSpec(level: .card, family: .breaks, drawn: .eventCard, feel: .crack, sound: .crack, painting: "moment.fire", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .supplierChange:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .supplierEnded:
            return MBEventSpec(level: .card, family: .dealLost, drawn: .eventCard, feel: .dealLost, sound: .dealLost, painting: "moment.deallost", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .payrollShort:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: .coinOut)
        case .loanTrouble:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: .bank)
        case .lendersWantCash:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: .bank)
        case .loanOnTrack:
            return MBEventSpec(level: .toast, family: .debt, drawn: .toast, feel: .outcomeGood, sound: .outcomeGood, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .overdraftExceeded:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: .hourglass)
        case .forcedSale:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: .forSale)
        case .creditRatingCut:
            return MBEventSpec(level: .card, family: .debt, drawn: .eventCard, feel: .outcomeBad, sound: .outcomeBad, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .yearEndTax:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.levy", sizedMoney: false, layout: nil, seal: nil, glyph: .gavel)
        case .accountFrozen:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.debt", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .gameOver:
            return MBEventSpec(level: .alarm, family: .debt, drawn: .alarm, feel: .powerDown, sound: .powerDown, painting: "moment.gameover", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .workerQuit:
            return MBEventSpec(level: .card, family: .personLeaves, drawn: .eventCard, feel: .personLeave, sound: .personLeave, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .managerResigns:
            return MBEventSpec(level: .card, family: .personLeaves, drawn: .eventCard, feel: .personLeave, sound: .personLeave, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .retirement:
            return MBEventSpec(level: .card, family: .personLeaves, drawn: .eventCard, feel: .personLeave, sound: .personLeave, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .partnerLeaves:
            return MBEventSpec(level: .card, family: .personLeaves, drawn: .eventCard, feel: .personLeave, sound: .personLeave, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .poachAttempt:
            return MBEventSpec(level: .card, family: .personLeaves, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .appointed:
            return MBEventSpec(level: .card, family: .personJoins, drawn: .eventCard, feel: .personJoin, sound: .personJoin, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .partnerJoins:
            return MBEventSpec(level: .card, family: .personJoins, drawn: .eventCard, feel: .personJoin, sound: .personJoin, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .serviceStory:
            return MBEventSpec(level: .toast, family: .personJoins, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .strike:
            return MBEventSpec(level: .alarm, family: .personLeaves, drawn: .alarm, feel: .alarm, sound: .alarm, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .personMinus)
        case .offerReceived:
            return MBEventSpec(level: .card, family: .dealSigned, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .contractOffer:
            return MBEventSpec(level: .card, family: .dealSigned, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .buyerWalked:
            return MBEventSpec(level: .card, family: .dealLost, drawn: .eventCard, feel: .dealLost, sound: .dealLost, painting: "moment.deallost", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .contractLost:
            return MBEventSpec(level: .card, family: .dealLost, drawn: .eventCard, feel: .dealLost, sound: .dealLost, painting: "moment.deallost", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .bigMeetingOffer:
            return MBEventSpec(level: .card, family: .dealSigned, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: "moment.contract", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .stakeBought:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.acquire", sizedMoney: false, layout: .contract, seal: "Acquired", glyph: nil)
        case .contractSigned:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.contract", sizedMoney: false, layout: .contract, seal: "Signed", glyph: nil)
        case .contractRenewed:
            return MBEventSpec(level: .card, family: .dealSigned, drawn: .eventCard, feel: .stamp, sound: .stamp, painting: nil, sizedMoney: false, layout: nil, seal: "Renewed", glyph: nil)
        case .tenderWon:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.tender", sizedMoney: false, layout: .tender, seal: "Won", glyph: nil)
        case .tenderLost:
            return MBEventSpec(level: .card, family: .dealLost, drawn: .eventCard, feel: .dealLost, sound: .dealLost, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .listed:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.listed", sizedMoney: false, layout: .listing, seal: "Listed", glyph: nil)
        case .breakdown:
            return MBEventSpec(level: .card, family: .breaks, drawn: .decisionCard, feel: .crack, sound: .crack, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .premisesDamage:
            return MBEventSpec(level: .card, family: .breaks, drawn: .decisionCard, feel: .crack, sound: .crack, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .ransomware:
            return MBEventSpec(level: .alarm, family: .breaks, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.cyber", sizedMoney: false, layout: nil, seal: nil, glyph: .lockedScreen)
        case .dataLeak:
            return MBEventSpec(level: .alarm, family: .breaks, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.cyber", sizedMoney: false, layout: nil, seal: nil, glyph: .lockedScreen)
        case .fire:
            return MBEventSpec(level: .alarm, family: .breaks, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.fire", sizedMoney: false, layout: nil, seal: nil, glyph: .flame)
        case .healthScare:
            return MBEventSpec(level: .alarm, family: .economy, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.economy", sizedMoney: false, layout: nil, seal: nil, glyph: .cross)
        case .lawsuit:
            return MBEventSpec(level: .card, family: .law, drawn: .decisionCard, feel: .gavel, sound: .gavel, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .gavel)
        case .courtWon:
            return MBEventSpec(level: .card, family: .law, drawn: .eventCard, feel: .outcomeGood, sound: .outcomeGood, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .rulesFavour:
            return MBEventSpec(level: .card, family: .law, drawn: .eventCard, feel: .outcomeGood, sound: .outcomeGood, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .courtLost:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .gavel)
        case .suedByParty:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .gavel)
        case .antitrust:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .gavel)
        case .investigation:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .magnifier)
        case .dirtyTrick:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .magnifier)
        case .scandal:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .newspaper)
        case .competitionAuthority:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .scales)
        case .licenceReview:
            return MBEventSpec(level: .alarm, family: .law, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.law", sizedMoney: false, layout: nil, seal: nil, glyph: .licence)
        case .tradeAssociation:
            return MBEventSpec(level: .card, family: .law, drawn: .eventCard, feel: .gavel, sound: .gavel, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .rivalOpens:
            return MBEventSpec(level: .card, family: .rival, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: "moment.rival", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .rivalPriceCut:
            return MBEventSpec(level: .card, family: .rival, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .rivalBust:
            return MBEventSpec(level: .card, family: .rival, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .rivalGroupMove:
            return MBEventSpec(level: .card, family: .rival, drawn: .eventCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .outvotedSold:
            return MBEventSpec(level: .alarm, family: .board, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.board", sizedMoney: false, layout: nil, seal: "Sold", glyph: nil)
        case .marketEvent:
            return MBEventSpec(level: .toast, family: .rival, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .marketCrashWarning:
            return MBEventSpec(level: .alarm, family: .economy, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.economy", sizedMoney: false, layout: nil, seal: nil, glyph: .chartDown)
        case .macroShock:
            return MBEventSpec(level: .alarm, family: .economy, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.economy", sizedMoney: false, layout: nil, seal: nil, glyph: .chartDown)
        case .stormComing:
            return MBEventSpec(level: .card, family: .weather, drawn: .decisionCard, feel: .rumble, sound: .thunder, painting: "moment.storm", sizedMoney: false, layout: nil, seal: nil, glyph: .storm)
        case .stormDamage:
            return MBEventSpec(level: .alarm, family: .weather, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.storm", sizedMoney: false, layout: nil, seal: nil, glyph: .storm)
        case .weatherForecast:
            return MBEventSpec(level: .toast, family: .weather, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .bigWeatherWarning:
            return MBEventSpec(level: .card, family: .weather, drawn: .eventCard, feel: .rumble, sound: .thunder, painting: "moment.storm", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .countryEvent:
            return MBEventSpec(level: .card, family: .economy, drawn: .eventCard, feel: .rumble, sound: .thunder, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .inflation:
            return MBEventSpec(level: .toast, family: .economy, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .trophy:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.trophy", sizedMoney: false, layout: .trophy, seal: "Won", glyph: nil)
        case .netWorthThreshold:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.million", sizedMoney: false, layout: .threshold, seal: nil, glyph: nil)
        case .levelUp:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: nil, sizedMoney: false, layout: .rank, seal: nil, glyph: nil)
        case .featureUnlocked:
            return MBEventSpec(level: .card, family: .reward, drawn: .eventCard, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .unlock)
        case .companyFeatureUnlocked:
            return MBEventSpec(level: .card, family: .reward, drawn: .eventCard, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: .unlock)
        case .newRank:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.rank", sizedMoney: false, layout: .rank, seal: nil, glyph: nil)
        case .ladderGoal:
            return MBEventSpec(level: .toast, family: .reward, drawn: .toast, feel: .stamp, sound: .outcomeGood, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .ambition:
            return MBEventSpec(level: .card, family: .reward, drawn: .eventCard, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .top50:
            return MBEventSpec(level: .card, family: .reward, drawn: .eventCard, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .richList:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.richlist", sizedMoney: false, layout: .threshold, seal: nil, glyph: nil)
        case .richListTopTen:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.richlist", sizedMoney: false, layout: .threshold, seal: "Top ten", glyph: nil)
        case .businessAwards:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.awards", sizedMoney: false, layout: .trophy, seal: nil, glyph: nil)
        case .firstYear:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.firstyear", sizedMoney: false, layout: .threshold, seal: nil, glyph: nil)
        case .weeklyRecord:
            return MBEventSpec(level: .card, family: .reward, drawn: .inPlace, feel: .rewardRise, sound: .reward, painting: "moment.record", sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .startupFounded:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.launch", sizedMoney: false, layout: .contract, seal: nil, glyph: nil)
        case .emergencyBoard:
            return MBEventSpec(level: .alarm, family: .board, drawn: .alarm, feel: .alarm, sound: .alarm, painting: "moment.board", sizedMoney: false, layout: nil, seal: nil, glyph: .boardTable)
        case .meetingItem:
            return MBEventSpec(level: .toast, family: .board, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .meetingResult:
            return MBEventSpec(level: .toast, family: .board, drawn: .toast, feel: nil, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .shareholderQuestion:
            return MBEventSpec(level: .card, family: .board, drawn: .decisionCard, feel: .cardLand, sound: .toast, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .cashLow:
            return MBEventSpec(level: .toast, family: .debt, drawn: .toast, feel: .cashLow, sound: .cashLow, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .firstSale:
            return MBEventSpec(level: .moment, family: .moneyIn, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.windfall", sizedMoney: false, layout: .sale, seal: "First sale", glyph: nil)
        case .firstCompanyFounded:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .holdLand, sound: .signature, painting: "moment.founding", sizedMoney: false, layout: .contract, seal: "Founded", glyph: nil)
        case .laterCompanyFounded:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .holdLand, sound: .signature, painting: nil, sizedMoney: false, layout: .contract, seal: "Founded", glyph: nil)
        case .hireSigned:
            return MBEventSpec(level: .card, family: .personJoins, drawn: .eventCard, feel: .personJoin, sound: .personJoin, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .loanApproved:
            return MBEventSpec(level: .moment, family: .dealSigned, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: "moment.loan", sizedMoney: false, layout: .contract, seal: "Approved", glyph: nil)
        case .luxuryAcquired:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: nil, sizedMoney: false, layout: .trophy, seal: "Acquired", glyph: nil)
        case .purchasePaid:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .inPlace, feel: .sealThud, sound: .till, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .orderFilled:
            return MBEventSpec(level: .toast, family: .moneyOut, drawn: .inPlace, feel: .sealThud, sound: .stamp, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .seasonClaimed:
            return MBEventSpec(level: .toast, family: .reward, drawn: .inPlace, feel: .rewardRise, sound: .reward, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .boxOpened:
            return MBEventSpec(level: .moment, family: .reward, drawn: .inPlace, feel: .holdClimb, sound: .boxBuild, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        case .alsoToday:
            return MBEventSpec(level: .moment, family: .reward, drawn: .moment, feel: .momentRise, sound: .momentRise, painting: nil, sizedMoney: false, layout: nil, seal: nil, glyph: nil)
        }
    }
}
