import XCTest

extension FeatureToursTests {

    func testT57_CompanyBackSteps() {
        step("back: Team opened from Manage goes back to Manage") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("company-tab-team", search: true) else { return .skip("no company Team page") }
            guard tapBack() else { return .fail("no Back on Team") }
            return onManage() ? .pass() : .fail("Back from Team did not land on Manage: \(signature().text)")
        }
        step("back: a swipe from the edge of Sales goes back to Manage") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("company-tab-sales", search: true) else { return .skip("no company Sales page") }
            swipeBackFromEdge()
            return onManage() ? .pass() : .fail("swipe from Sales did not land on Manage: \(signature().text)")
        }
        step("back: Customers opened from Manage goes back to Manage") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("manage-customers", search: true) else { return .skip("no Customers tile") }
            guard tapBack() else { return .fail("no Back on Customers") }
            return onManage() ? .pass() : .fail("Back from Customers did not land on Manage: \(signature().text)")
        }
        step("back: Growth, then Customers, goes back to Manage") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("manage-growth", search: true), tapID("growth-customers", wait: 4, search: true) else { return .skip("no Growth page") }
            guard find(wait: 4, { (h: Hit) -> Bool in h.id == "sales-part-customers" }) != nil else { return .fail("Customers did not open: \(signature().text)") }
            guard tapBack() else { return .fail("no Back on Customers") }
            return onManage() ? .pass() : .fail("Back did not land on Manage: \(signature().text)")
        }
        step("back: a sub-page of the price page goes back to the price") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("company-tab-sales", search: true), tapPrefix("sales-item-") else { return .skip("no item on sale") }
            guard tapID("item-price-parts", wait: 4, search: true) else { return .skip("the price is set by someone else") }
            guard tapBack() else { return .fail("no Back on What is in it") }
            return has("item-price-parts", wait: 4) ? .pass() : .fail("Back left the item: \(signature().text)")
        }
        step("back: the agency offers go back to the request") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("manage-marketing", search: true), tapID("marketing-ask", wait: 4) else { return .skip("no marketing request") }
            guard has("marketing-back", wait: 4) else { return .skip("no agency offers") }
            guard tapBack() else { return .fail("no Back on the offers") }
            return has("marketing-ask", wait: 4) ? .pass() : .fail("Back left Marketing: \(signature().text)")
        }
        step("back: a swipe on a manager sub-page goes back to the manager") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("manager-row", search: true), tapID("manager-did", wait: 4, search: true) else { return .skip("no manager hired") }
            swipeBackFromEdge()
            return has("manager-did", wait: 4) ? .pass() : .fail("the swipe left the manager: \(signature().text)")
        }
        step("back: a step of a worker profile goes back to the profile") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("company-tab-team", search: true) else { return .skip("no company Team page") }
            let worker: (Hit) -> Bool = { $0.type == .button && $0.id.hasPrefix("team-worker-") }
            if find(wait: 2, worker) == nil, let group = bringIn({ $0.type == .button && $0.id.hasPrefix("team-group-") }, wait: 2, search: true) { touch(group) }
            guard let row = bringIn(worker, wait: 2, search: true) else { return .skip("no worker on the roster") }
            touch(row)
            guard has("worker-discuss", wait: 4) else { return .fail("the worker profile did not open: \(signature().text)") }
            guard tapID("worker-duty", wait: 3, search: true) else { return .skip("no course or duty row") }
            guard tapBack() else { return .fail("no Back on the course step") }
            return has("worker-discuss", wait: 4) ? .pass() : .fail("Back skipped the profile: \(signature().text)")
        }
        step("back: the map for a new location has a Close that returns to the form") {
            guard openCompany("Caf"), tapID("company-tab-manage"), tapID("manage-places", search: true), tapID("location-add", wait: 4, search: true), tapID("store-on-map", wait: 4, search: true) else { return .skip("no map door") }
            guard has("city-picker", wait: 6) else { return .fail("the map did not open: \(signature().text)") }
            guard tapText("Close") else { return .fail("no Close on the map") }
            return has("store-on-map", wait: 4) ? .pass() : .fail("Close did not return to the form: \(signature().text)")
        }
    }

    private func onManage() -> Bool { find(wait: 4, { (h: Hit) -> Bool in h.id == "manage-customers" }) != nil }
}
