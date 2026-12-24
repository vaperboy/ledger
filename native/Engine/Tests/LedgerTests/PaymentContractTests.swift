import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
import Property
import SaveSystem
import PlayerMarket
@testable import Simulation

final class PaymentContractTests: XCTestCase {
    private func game(cash: Double = 20_000_000_000) throws -> GameEngine { try BuildTestSupport.engine(cash: cash) }

    private func city(_ e: GameEngine) -> String { BuildTestSupport.cityID(e) }

    private func signPlot(_ e: inout GameEngine, kind: BuildingKind = .house, district: String = "Riverside") throws -> (Int, AssetRef) {
        let id = try e.signPlotContract(cityID: city(e), district: district, intendedKind: kind).get()
        return (id, try XCTUnwrap(e.state.paymentContract(id)?.assets.first))
    }

    private func setCash(_ e: inout GameEngine, _ value: Double) { e.update { s, _, _ in Ledger.set(&s, to: value) } }

    private func collect(_ e: inout GameEngine, days: Int = 1) {
        for _ in 0..<days {
            e.update { s, _, _ in
                s.day += 1
                if s.day > 6 { s.day = 0; s.week += 1 }
                ContractPayments.collectDay(&s)
            }
        }
    }

    private func contract(_ e: GameEngine, _ id: Int) throws -> PaymentContract { try XCTUnwrap(e.state.paymentContract(id)) }

    private func makeLate(_ e: inout GameEngine, _ id: Int) {
        setCash(&e, 0)
        collect(&e, days: 1 + PaymentContractTuning.graceDays)
    }

    func testAPlotQuoteSplitsTodaysPriceAndChangesNothing() throws {
        var e = try game()
        let before = e.state
        let q = try e.quotePlotContract(cityID: city(e), district: "Riverside", intendedKind: .house).get()
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertEqual(e.state.nextID, before.nextID)
        XCTAssertTrue(e.state.paymentContracts.isEmpty)
        let ref = try e.buyPlot(cityID: city(e), district: "Riverside", intendedKind: .house).get()
        let plot = try XCTUnwrap(e.state.plot(ref))
        XCTAssertEqual(q.cashPrice, plot.price)
        XCTAssertEqual(q.lines.map(\.id), ["land", "legal", "preparation"])
        XCTAssertEqual(q.lines.reduce(0) { $0 + $1.amount }, plot.price)
        XCTAssertEqual(q.contractPrice, jsRound(plot.price * 1.04))
        XCTAssertEqual(q.deposit, jsRound(q.contractPrice * 0.2))
        XCTAssertEqual(q.termDays, 130)
        XCTAssertEqual(q.minimumDaily, ((q.contractPrice - q.deposit) / 130).rounded(.up))
        XCTAssertNil(q.signBlock)
    }

    func testSigningPaysTheDepositAndNetWorthOnlyMovesByTheMarkupInIt() throws {
        var e = try game()
        let cash = e.state.cash
        let worth = e.netWorth.total
        let (id, ref) = try signPlot(&e)
        let c = try contract(e, id)
        XCTAssertEqual(cash - e.state.cash, c.deposit, accuracy: 0.5)
        XCTAssertEqual(c.paid, c.deposit)
        XCTAssertEqual(e.state.buildingValue(ref), c.cashPrice, accuracy: 1)
        XCTAssertEqual(e.state.contractDebt, c.cashPrice - c.principal(paid: c.deposit), accuracy: 0.5)
        XCTAssertEqual(worth - e.netWorth.total, c.deposit - c.principal(paid: c.deposit), accuracy: 2)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheDailyPaymentIsCollectedExactlyOncePerDayAndEndsOnTime() throws {
        var e = try game()
        let (id, _) = try signPlot(&e)
        let start = try contract(e, id)
        let cash = e.state.cash
        e.update { s, _, _ in ContractPayments.collectDay(&s) }
        XCTAssertEqual(e.state.cash, cash)
        collect(&e)
        e.update { s, _, _ in ContractPayments.collectDay(&s) }
        XCTAssertEqual(cash - e.state.cash, start.minimumDaily, accuracy: 0.5)
        collect(&e, days: 129)
        let done = try contract(e, id)
        XCTAssertEqual(done.state, .settled)
        XCTAssertEqual(done.paid, done.contractPrice)
        XCTAssertEqual(e.state.contractDebt, 0)
        XCTAssertEqual(cash - e.state.cash, start.contractPrice - start.deposit, accuracy: 0.5)
    }

    func testNextDayCollectsThePayment() throws {
        var e = try game()
        let (id, _) = try signPlot(&e)
        let before = e
        e.nextDay()
        let c = try contract(e, id)
        XCTAssertEqual(c.paid, c.deposit + c.minimumDaily)
        let report = e.dayReport(from: before, fresh: [])
        XCTAssertEqual(report.lines.first { $0.id == "contracts" }?.amount, -c.minimumDaily)
    }

    func testPayingExtraAndInFullKeepsTheMarkup() throws {
        var e = try game()
        let (id, _) = try signPlot(&e)
        let start = try contract(e, id)
        XCTAssertEqual(e.setContractDailyPayment(id, amount: start.minimumDaily - 1), .belowMinimumDaily)
        XCTAssertNil(e.setContractDailyPayment(id, amount: start.minimumDaily * 2))
        XCTAssertEqual(try e.payContract(id, amount: 1000).get(), 1000)
        XCTAssertEqual(try contract(e, id).remaining, start.contractPrice - start.deposit - 1000)
        let cash = e.state.cash
        let paid = try e.payContractInFull(id).get()
        XCTAssertEqual(paid, start.contractPrice - start.deposit - 1000)
        XCTAssertEqual(cash - e.state.cash, paid, accuracy: 0.5)
        XCTAssertEqual(try contract(e, id).state, .settled)
        XCTAssertEqual(try contract(e, id).paid, start.contractPrice)
        XCTAssertEqual(e.payContract(id, amount: 1).failure, .alreadySettled)
        XCTAssertEqual(e.state.stats.interestPaid, start.contractPrice - start.cashPrice, accuracy: 2)
    }

    func testAShortfallTurnsLateAfterTheGraceDaysFreezesAndIsCured() throws {
        var e = try game()
        let (id, ref) = try signPlot(&e)
        let start = try contract(e, id)
        let credit = e.state.credit
        setCash(&e, 10)
        collect(&e)
        XCTAssertEqual(e.state.cash, 0, accuracy: 0.5)
        XCTAssertEqual(try contract(e, id).overdue, start.minimumDaily - 10)
        XCTAssertEqual(try contract(e, id).state, .active)
        collect(&e, days: 2)
        XCTAssertEqual(try contract(e, id).state, .active)
        collect(&e)
        XCTAssertEqual(try contract(e, id).state, .late)
        XCTAssertEqual(e.state.credit, credit - 4)
        let notices = e.state.messages.filter { $0.actionID == ContractPayments.lateAction }
        XCTAssertEqual(notices.count, 1)
        XCTAssertTrue(e.queuedEvents.contains { $0.message.actionID == ContractPayments.lateAction && $0.severity == .serious })
        XCTAssertEqual(e.contractStatus(id)?.frozenReason, .assetFrozen)
        XCTAssertEqual(e.frozenReason(ref), .assetFrozen)
        collect(&e, days: 7)
        let late = try contract(e, id)
        XCTAssertEqual(late.lateFees, jsRound(late.overdue * 0.01))
        XCTAssertEqual(e.state.messages.filter { $0.actionID == ContractPayments.lateAction }.count, 1)
        setCash(&e, 1_000_000_000)
        collect(&e)
        let cured = try contract(e, id)
        XCTAssertEqual(cured.state, .active)
        XCTAssertEqual(cured.overdue, 0)
        XCTAssertEqual(cured.lateFees, 0)
        XCTAssertNil(e.frozenReason(ref))
        XCTAssertEqual(e.state.messages.filter { $0.actionID == ContractPayments.lateAction && $0.status == "open" }.count, 0)
    }

    func testTheLateEventCanPayWhatIsOverdue() throws {
        var e = try game()
        let (id, _) = try signPlot(&e)
        makeLate(&e, id)
        let message = try XCTUnwrap(e.state.messages.first { $0.actionID == ContractPayments.lateAction })
        XCTAssertNotNil(e.refusal(messageID: message.id, option: 0))
        XCTAssertFalse(e.answer(messageID: message.id, option: 0))
        setCash(&e, 1_000_000_000)
        XCTAssertTrue(e.answer(messageID: message.id, option: 0))
        XCTAssertEqual(try contract(e, id).state, .active)
    }

    func testALateAssetCannotBeBuiltOnOrSoldAndNothingNewCanBeSigned() throws {
        var e = try game()
        let (id, ref) = try signPlot(&e)
        makeLate(&e, id)
        setCash(&e, 1_000_000_000)
        XCTAssertEqual(e.startBuild(plot: ref, kind: .house, floors: 1, mode: .selfManaged).failure, .assetFrozen)
        XCTAssertEqual(e.listPlotForSale(plot: ref, price: 100_000), .refused(ContractRefusal.assetFrozen.message))
        XCTAssertEqual(e.signPlotContract(cityID: city(e), district: "Old Town", intendedKind: .house).failure, .lateContract)
        XCTAssertEqual(e.quotePlotContract(cityID: city(e), district: "Old Town", intendedKind: .house).map(\.signBlock), .success(.lateContract))
        XCTAssertNotNil(e.state.plot(ref))
    }

    func testAnUnpaidPlotCannotBeSoldButCanBeBuiltOnRightAway() throws {
        var e = try game()
        let (id, ref) = try signPlot(&e)
        XCTAssertEqual(e.listPlotForSale(plot: ref, price: 100_000), .refused(ContractRefusal.unpaidContract.message))
        _ = try e.startBuild(plot: ref, kind: .house, floors: 1, mode: .selfManaged).get()
        XCTAssertEqual(try contract(e, id).state, .active)
    }

    func testTheContractorPriceEqualsTodaysCashCostAndTheBuildPaysNothingElse() throws {
        var e = try game()
        let ref = try e.buyPlot(cityID: city(e), district: "Riverside", intendedKind: .house).get()
        let q = try e.quoteConstructionContract(plot: ref, kind: .house, floors: 1).get()
        var cashEngine = e
        let cashBefore = cashEngine.state.cash
        _ = try cashEngine.startBuild(plot: ref, kind: .house, floors: 1, mode: .projectManager).get()
        for _ in 0..<200 where !cashEngine.state.buildProjects.isEmpty { BuildTestSupport.week(&cashEngine) }
        XCTAssertTrue(cashEngine.state.buildProjects.isEmpty)
        XCTAssertEqual(cashBefore - cashEngine.state.cash - (cashEngine.state.books.totals.year["oth"] ?? 0), q.cashPrice, accuracy: q.cashPrice * 0.001 + 100)
        XCTAssertEqual(q.lines.map(\.id), ["materials", "crew", "permits", "contractor"])
        XCTAssertEqual(q.crew, 4)
        XCTAssertEqual(q.capacity, 1)
        XCTAssertGreaterThan(try XCTUnwrap(q.buildDays), 0)

        let worth = e.netWorth.total
        let cash = e.state.cash
        let id = try e.signConstructionContract(plot: ref, kind: .house, floors: 1).get()
        let c = try contract(e, id)
        XCTAssertEqual(c.cashPrice, q.cashPrice)
        XCTAssertEqual(cash - e.state.cash, c.deposit, accuracy: 0.5)
        XCTAssertEqual(worth - e.netWorth.total, c.deposit - c.principal(paid: c.deposit), accuracy: 2)
        XCTAssertEqual(c.workInProgress, c.cashPrice)
        let afterSigning = e.state.cash
        BuildTestSupport.week(&e, count: (try XCTUnwrap(q.buildDays)) / 7 + 1)
        XCTAssertTrue(e.state.buildProjects.isEmpty)
        XCTAssertEqual(try contract(e, id).workInProgress, 0)
        let built = try XCTUnwrap(e.state.buildingsOwned().first)
        XCTAssertEqual(try contract(e, id).assets, [built.assetRef])
        XCTAssertLessThan(afterSigning - e.state.cash, c.cashPrice * 0.01)
    }

    func testALateConstructionContractStopsTheWork() throws {
        var e = try game()
        let ref = try e.buyPlot(cityID: city(e), district: "Riverside", intendedKind: .house).get()
        let id = try e.signConstructionContract(plot: ref, kind: .house, floors: 1).get()
        makeLate(&e, id)
        let before = e.state.buildProjects
        BuildTestSupport.week(&e, count: 10)
        XCTAssertEqual(e.state.buildProjects, before)
        setCash(&e, 1_000_000_000)
        _ = try e.payContract(id, amount: try contract(e, id).owedNow).get()
        BuildTestSupport.week(&e)
        XCTAssertNotEqual(e.state.buildProjects, before)
    }

    func testAPlotStillBeingPaidForPassesItsContractToTheBuilding() throws {
        var e = try game()
        let (id, ref) = try signPlot(&e)
        _ = try e.signConstructionContract(plot: ref, kind: .house, floors: 1).get()
        BuildTestSupport.week(&e, count: 80)
        let built = try XCTUnwrap(e.state.buildingsOwned().first)
        XCTAssertEqual(try contract(e, id).assets, [built.assetRef])
        makeLate(&e, id)
        XCTAssertEqual(e.setTownRent(building: built.assetRef).failure, .assetFrozen)
        XCTAssertEqual(e.upgradeBuilding(built.assetRef, scope: .addFloors(count: 1), mode: .selfManaged).failure, .assetFrozen)
        XCTAssertEqual(e.listBuildingForRent(building: built.assetRef, monthlyRent: 1000, termMonths: 12), .refused(ContractRefusal.assetFrozen.message))
    }

    private func cafe(_ e: inout GameEngine) throws -> (Int, CompanySetup.Listing) {
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city(e), size: 1, name: nil, pick: .init(listingIndex: 0, buy: false)) else { throw SetupFailure("not started") }
        return (out.companyID, try XCTUnwrap(e.premisesListings(companyID: out.companyID).dropFirst().first))
    }

    func testPremisesOnASellerContractOrTheMortgage() throws {
        var e = try game(cash: 500_000_000)
        let (company, listing) = try cafe(&e)
        let seller = try e.quotePremisesContract(companyID: company, listing: listing, financing: .sellerContract).get()
        let bank = try e.quotePremisesContract(companyID: company, listing: listing, financing: .bankMortgage).get()
        XCTAssertNil(seller.signBlock)
        XCTAssertNil(bank.signBlock)
        XCTAssertEqual(seller.cashPrice, bank.cashPrice)
        XCTAssertEqual(seller.termDays, 365)
        XCTAssertEqual(bank.deposit, jsRound(seller.cashPrice * 0.35))
        XCTAssertEqual(bank.termDays, 180 * 30)

        var mortgaged = e
        let loanID = try mortgaged.signPremisesContract(companyID: company, listing: listing, financing: .bankMortgage).get()
        XCTAssertTrue(mortgaged.state.paymentContracts.isEmpty)
        XCTAssertEqual(mortgaged.contractStatus(loanID)?.financing, .bankMortgage)
        XCTAssertEqual(mortgaged.contractStatus(loanID)?.paid, bank.deposit)

        let id = try e.signPremisesContract(companyID: company, listing: listing, financing: .sellerContract).get()
        let c = try contract(e, id)
        XCTAssertEqual(c.assets, [listing.building])
        XCTAssertEqual(c.companyID, company)
        XCTAssertTrue(e.state.loans.allSatisfy { $0.name != "Commercial mortgage" })
        XCTAssertTrue(e.state.premises(ofBusiness: company).owned)
        XCTAssertEqual(e.state.premises(ofBusiness: company).value, c.cashPrice)
        XCTAssertNil(SaleListings.contractBlock(e.state, companyID: company))
        var late = e
        late.update { s, _, _ in var c = s.paymentContracts[0]; c.state = .late; s.storeContract(c) }
        XCTAssertNotNil(SaleListings.contractBlock(late.state, companyID: company))
        XCTAssertTrue(late.listBusinessForSale(companyID: company, price: 1_000_000).isRefused)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testAFranchiseEntryFeeCanBePaidByContract() throws {
        var e = try ScenarioTests.engine()
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        let w = World(state: e.state, data: e.data)
        let brand = try XCTUnwrap(["cafe", "gym", "barber", "bakery"].lazy.compactMap { FranchiseBrands.brands($0, country: e.state.homeCountryCode, w).first { $0.openness == "open" } }.first)
        XCTAssertEqual(e.applyToFranchiseBrand(brand.id), .ok)
        let fee = e.franchiseEntryFee(brand)
        e.signFranchiseTerms(brand.id, terms: FranchiseBrands.Terms(fee: fee, royalty: brand.royalty, marketing: brand.marketingFund, cover: 1, rent: 0, vehicles: 0, building: 0, brandID: brand.id))
        let q = try e.quoteFranchiseContract(brandID: brand.id, cityID: city(e)).get()
        XCTAssertEqual(q.cashPrice, jsRound(fee))
        XCTAssertEqual(q.termDays, 365)
        let outcome = try e.signFranchiseContract(brandID: brand.id, cityID: city(e), name: nil, pick: nil).get()
        let c = try XCTUnwrap(e.state.paymentContracts.first)
        XCTAssertEqual(c.companyID, outcome.companyID)
        XCTAssertEqual(c.cashPrice, jsRound(fee))
        XCTAssertEqual(c.paid, c.deposit)
        XCTAssertTrue(e.state.company(outcome.companyID)?.value("franchise")["fran"].bool ?? false)
    }

    func testExpandingAbroadByContractCostsWhatItCostsInCash() throws {
        var e = try game(cash: 500_000_000)
        let (company, _) = try cafe(&e)
        e.update { s, _, _ in
            guard let i = s.companyIndex(company) else { return }
            s.companies[i].status = .open
            s.companies[i].reputation = 80
        }
        let option = try XCTUnwrap(e.abroadOptions(companyID: company).first)
        let q = try e.quoteExpansionContract(companyID: company, countryCode: option.countryCode).get()
        var cashEngine = e
        let before = cashEngine.state.cash
        _ = try cashEngine.expandAbroad(companyID: company, countryCode: option.countryCode).get()
        XCTAssertEqual(before - cashEngine.state.cash, q.cashPrice, accuracy: 2)
        let cash = e.state.cash
        let id = try e.signExpansionContract(companyID: company, countryCode: option.countryCode).get()
        let c = try contract(e, id)
        XCTAssertEqual(c.cashPrice, q.cashPrice)
        XCTAssertEqual(cash - e.state.cash, c.deposit, accuracy: 0.5)
        XCTAssertNotEqual(c.companyID, company)
    }

    private func founding(_ e: inout GameEngine, pick: NewCompanyPlan.Pick) -> Result<NewCompanyOutcome, CompanySetup.StartError> {
        e.startCompanyChoosingPremises(tradeID: "cafe", cityID: city(e), size: 1, name: nil, pick: pick)
    }

    private func second() throws -> (GameEngine, NewCompanyPlan, NewCompanyPlan.PremisesOption) {
        let e = try game(cash: 500_000_000)
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city(e), size: 1))
        return (e, plan, try XCTUnwrap(plan.options.first))
    }

    func testBuyingAtFoundingThatCannotBePaidFoundsNothing() throws {
        var (e, plan, option) = try second()
        setCash(&e, plan.registrationAndCapital + 100)
        let before = e.state
        let result = founding(&e, pick: .init(listingIndex: option.index, buy: true))
        guard case .failure = result else { return XCTFail("founded without the premises it was buying") }
        XCTAssertEqual(e.state.companies.count, before.companies.count)
        XCTAssertEqual(e.state.cash, before.cash)
    }

    func testThePlanForBuyingAsksOnlyForTheCheapestChoice() throws {
        let (e, _, option) = try second()
        let plan = try XCTUnwrap(e.newCompanyPlan(tradeID: "cafe", cityID: city(e), size: 1, pick: .init(listingIndex: option.index, buy: true)))
        let deposit = PaymentContract.deposit(contractPrice: PaymentContract.contractPrice(cashPrice: option.purchasePrice))
        XCTAssertEqual(plan.premisesCost, deposit + option.fitOut, accuracy: 0.5)
    }

    private func franchise() throws -> (GameEngine, FranchiseBrands.Brand) {
        var e = try ScenarioTests.engine()
        e.update { s, _, _ in Ledger.move(&s, 500_000_000, why: "Test funds") }
        let w = World(state: e.state, data: e.data)
        let brand = try XCTUnwrap(["cafe", "gym", "barber", "bakery"].lazy.compactMap { FranchiseBrands.brands($0, country: e.state.homeCountryCode, w).first { $0.openness == "open" } }.first)
        XCTAssertEqual(e.applyToFranchiseBrand(brand.id), .ok)
        e.signFranchiseTerms(brand.id, terms: FranchiseBrands.Terms(fee: e.franchiseEntryFee(brand), royalty: brand.royalty, marketing: brand.marketingFund, cover: 1, rent: 0, vehicles: 0, building: 0, brandID: brand.id))
        return (e, brand)
    }

    func testAFranchiseThatCannotBuyItsPlaceOpensNothing() throws {
        var (e, brand) = try franchise()
        let q = try e.quoteFranchiseContract(brandID: brand.id, cityID: city(e)).get()
        setCash(&e, q.deposit + 30_000)
        let before = e.state
        let result = e.signFranchiseContract(brandID: brand.id, cityID: city(e), name: nil, pick: .init(listingIndex: 0, buy: true))
        guard case .failure = result else { return XCTFail("opened without the place it was buying") }
        XCTAssertEqual(e.state.companies.count, before.companies.count)
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertTrue(e.state.paymentContracts.isEmpty)
    }

    private func order(_ e: GameEngine, _ option: NewCompanyPlan.PremisesOption, buy: Bool = true) -> FoundingOrder {
        FoundingOrder(tradeID: "cafe", cityID: city(e), size: 1, name: "Corner", pick: .init(listingIndex: option.index, buy: buy))
    }

    func testFoundingAsksForTheSellerDepositAndSignsOneStep() throws {
        var (e, plan, option) = try second()
        let fees = plan.registrationAndCapital
        let seller = PaymentContract.deposit(contractPrice: PaymentContract.contractPrice(cashPrice: option.purchasePrice))
        XCTAssertLessThan(seller, option.downPayment)
        setCash(&e, fees + option.fitOut + (seller + option.downPayment) / 2)
        let o = order(e, option)
        XCTAssertNil(e.premisesChoiceRefusal(o))
        let before = e.state
        let quote = try e.quoteFoundingPremises(o, financing: .sellerContract).get()
        XCTAssertNil(quote.signBlock)
        XCTAssertEqual(quote.deposit, seller)
        XCTAssertEqual(try e.quoteFoundingPremises(o, financing: .bankMortgage).get().signBlock, .notEnoughCash)
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertEqual(e.state.companies.count, before.companies.count)
        XCTAssertEqual(e.signFoundingPremises(o, financing: .bankMortgage).failure, .notEnoughCash)
        XCTAssertEqual(e.state.companies.count, before.companies.count)
        XCTAssertEqual(e.state.cash, before.cash)
        let signed = try e.signFoundingPremises(o, financing: .sellerContract).get()
        let c = try contract(e, signed.contractID)
        XCTAssertEqual(c.companyID, signed.outcome.companyID)
        XCTAssertEqual(c.deposit, seller)
        XCTAssertTrue(e.state.premises(ofBusiness: signed.outcome.companyID).owned)
        XCTAssertTrue(e.state.loans.allSatisfy { $0.name != "Commercial mortgage" })
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testTheFirstCompanyBuysOnAContractAndStartsWithTheSameMoney() throws {
        let fresh = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 9, story: .fresh, tutorial: true)
        let cityID = fresh.state.player.cityID
        let size = try XCTUnwrap(fresh.affordableStartSize(tradeID: "cafe", cityID: cityID))
        let option = try XCTUnwrap(fresh.newCompanyPlan(tradeID: "cafe", cityID: cityID, size: size)?.options.min { $0.purchasePrice < $1.purchasePrice })
        let o = FoundingOrder(tradeID: "cafe", cityID: cityID, size: size, name: "Corner", pick: .init(listingIndex: option.index, buy: true))
        let plan = try XCTUnwrap(fresh.newCompanyPlan(tradeID: "cafe", cityID: cityID, size: size, pick: o.pick))
        XCTAssertEqual(plan.pick?.financing, .sellerContract)
        let quote = try XCTUnwrap(plan.firstRun)
        XCTAssertNil(quote.refusal)
        XCTAssertNil(fresh.premisesChoiceRefusal(o))
        var e = fresh
        let signed = try e.signFoundingPremises(o, financing: .sellerContract).get()
        XCTAssertEqual(e.state.rest["start"]?["own"].double, fresh.state.rest["start"]?["own"].double)
        XCTAssertEqual(OpeningLoan.amount(e.state), quote.loan, accuracy: 1)
        XCTAssertEqual(e.state.cash, quote.cashAfter, accuracy: 1)
        XCTAssertEqual(try contract(e, signed.contractID).companyID, signed.outcome.companyID)
        XCTAssertEqual(e.state.company(signed.outcome.companyID)?.status, .open)
    }

    func testAPlaceTheNewCompanyCannotTakeIsRefusedOnTheChoice() throws {
        var (e, plan, option) = try second()
        setCash(&e, plan.registrationAndCapital + 100)
        XCTAssertEqual(e.premisesChoiceRefusal(order(e, option, buy: false)), .notEnoughCash)
        XCTAssertEqual(e.premisesChoiceRefusal(order(e, option)), .notEnoughCash)
        XCTAssertEqual(e.premisesChoiceRefusal(FoundingOrder(tradeID: "cafe", cityID: city(e), size: 1, name: nil, pick: .init(listingIndex: 99, buy: true))), .premisesUnavailable)
    }

    func testAFranchiseAndItsPlaceAreSignedTogether() throws {
        var (e, brand) = try franchise()
        let q = try e.quoteFranchisePremises(brandID: brand.id, cityID: city(e), listingIndex: 0, financing: .sellerContract).get()
        XCTAssertNil(q.signBlock)
        XCTAssertTrue(e.state.companies.isEmpty)
        let out = try e.signFranchiseContract(brandID: brand.id, cityID: city(e), name: nil, pick: .init(listingIndex: 0, buy: true, financing: .sellerContract)).get()
        XCTAssertEqual(e.state.paymentContracts.map(\.subject).sorted { $0.rawValue < $1.rawValue }, [.franchiseSite, .premises])
        XCTAssertEqual(Set(e.state.paymentContracts.compactMap(\.companyID)), [out.companyID])
        XCTAssertTrue(e.state.premises(ofBusiness: out.companyID).owned)
    }

    private func onSale(_ e: inout GameEngine, seller: OwnerRef) throws -> (Int, PlaceMarket.Offer) {
        let (company, listing) = try cafe(&e)
        let building = listing.building
        let world = World(state: e.state, data: e.data)
        let bd = try XCTUnwrap(e.data.catalog["cafe"])
        let record = try XCTUnwrap(CompanySetup.offeredBuildings(for: try XCTUnwrap(e.state.company(company)), bd, world).first { $0.ref == building })
        let price = try XCTUnwrap(e.premisesTerms(companyID: company, listing: listing)).purchasePrice.rounded()
        var listed: Result<Int, MarketError> = .failure(.noValue)
        e.update { s, _, _ in
            if !s.holdings.contains(building) { try? s.holdings.add(record) }
            try? s.holdings.transfer(building, to: seller)
            s.setBuildingDetail(building, BuildingDetail.value, .number(price))
            var market = s.marketWorld
            listed = ListingActions.add(to: &market.market,
                                        request: ListingRequest(seller: seller, kind: .buildingForSale, countryCode: s.homeCountryCode, assets: [building], unitPrice: price),
                                        today: s.marketToday, basePrice: price)
            s.marketWorld = market
        }
        _ = try listed.get()
        return (company, try XCTUnwrap(e.placeOffers().first { $0.listing.building == building }))
    }

    func testABuildingOnSaleByAComputerSellerCanBeBoughtOnAContract() throws {
        var e = try game(cash: 500_000_000)
        let seller = try XCTUnwrap(ComputerLandlords.owners(countryCode: "UK", seed: e.state.seed).first)
        let (company, offer) = try onSale(&e, seller: seller)
        XCTAssertTrue(offer.contractAvailable)
        let q = try e.quoteListingContract(companyID: company, offerID: offer.id).get()
        XCTAssertEqual(q.cashPrice, offer.price)
        XCTAssertNil(q.signBlock)
        let cash = e.state.cash
        let held = e.state.premises(ofBusiness: company).deposit
        let id = try e.signListingContract(companyID: company, offerID: offer.id).get()
        let c = try contract(e, id)
        XCTAssertEqual(cash + held - e.state.cash, c.deposit, accuracy: 1)
        XCTAssertEqual(c.assets, [offer.listing.building])
        XCTAssertEqual(e.state.premises(ofBusiness: company).building, offer.listing.building)
        XCTAssertTrue(e.state.premises(ofBusiness: company).owned)
        XCTAssertEqual(e.listBuildingForSale(building: offer.listing.building, price: offer.price), .refused(ContractRefusal.unpaidContract.message))
    }

    func testABuildingOnSaleByAPlayerStaysCash() throws {
        var e = try game(cash: 500_000_000)
        let (company, offer) = try onSale(&e, seller: .player("real-player"))
        XCTAssertFalse(offer.contractAvailable)
        XCTAssertEqual(e.quoteListingContract(companyID: company, offerID: offer.id).map(\.cashPrice), .failure(.premisesUnavailable))
        XCTAssertEqual(e.signListingContract(companyID: company, offerID: offer.id).failure, .premisesUnavailable)
    }

    func testContractsSurviveASaveAndAnOldSaveHasNone() throws {
        var e = try game()
        let (id, _) = try signPlot(&e)
        collect(&e)
        let data = try JSONEncoder().encode(e.state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertEqual(back.paymentContract(id), e.state.paymentContract(id))
        let (store, dir) = try SaveVersionTests.store()
        try SaveVersionTests.place(try SaveVersionTests.fixture("save_native_v22_cafe"), in: dir)
        let old = try store.load()
        XCTAssertTrue(old.paymentContracts.isEmpty)
        XCTAssertEqual(old.contractDebt, 0)
        XCTAssertNil(old.rest[StateKey.paymentContracts])
    }
}
