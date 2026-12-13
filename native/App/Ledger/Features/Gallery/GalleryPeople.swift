#if DEBUG
import SwiftUI

extension GalleryCatalog {
    static var people: GallerySection {
        let showcase = "Showcase with -showcase-trades construction,realdev,cleaning"
        func open(_ id: String, _ title: String, _ route: String, _ note: String) -> GalleryEntry {
            GalleryEntry(id: id, title: title, note: note, changesGame: false, run: { s, ent in _ = TestHookRunner.open(route, store: s, ent: ent) })
        }
        return GallerySection(id: "people", title: "People", entries: [
            open("gallery-people-team", "Team wall", "company:cafe:staff", "Faces with mood rings and costs."),
            open("gallery-people-hire", "Hire", "hire:cafe", "The hiring screen."),
            open("gallery-people-contracts", "Volume contracts", "company:cleaning:customers", showcase),
            open("gallery-people-jobs", "Jobs and tenders", "company:construction:projects", showcase),
            open("gallery-people-developments", "Developments", "company:realdev:projects", showcase),
            open("gallery-people-group-projects", "Group work", "group", "The group page."),
            GalleryEntry(id: "gallery-people-licences", title: "Licences", note: "The licences page of a cafe.", changesGame: false, run: { s, _ in
                guard let id = s.engine?.state.companies.first(where: { $0.type == "cafe" })?.id else { return }
                s.selectTab(.company)
                s.push(.ops(id, OpsPart.licences.rawValue))
            }),
        ])
    }
}
#endif
