# Rule choices

## 25 Dec: manager behind target
- A manager behind target offers up to three things: more money to work with, more time, an easier target. Why: these are the three a real owner gives, and each already maps to something the manager is judged or limited by.
- More money is one budget step a week more (a manager who asks first gets the current budget to spend without asking; Full trust has no limit, so it is not offered). Why: a step is what the budget stepper already moves.
- More time lasts to the first month end at least 4 weeks away: that month end cannot lower how much they like the job, count as a bad month or start the "do we keep them" talk; liking the job rises by 4 at once. Why: months are 4 or 5 weeks, so this always covers one judgment.
- An easier target is half way between today and the old target (profit), or one tenth of a star up (rating). Why: half way is a step a ten-year-old can follow and is never "already done".
- Stepping in for a week was not added. Why: a company with a manager takes none of the owner's hours, so it would need a second rule for the same thing; the three above cover support and time.

## 25 Dec, package map-calm
- **Where names, tags and marks live.** In one layer above the map tiles (`CityMapTagLayer`), fed by one plan (`CityMapContent.callouts`). Tiles are drawn at a rounded zoom and cannot know the selection, so sizes, limits and "only the selected place" could not be right there.
- **Every threshold is in `CityMapCalm`.** Far is under zoom 0.55, close is from 1.5. The map opens at 1.0, so a new player sees streets and their own places, and no price tag.
- **No names while a layer or a view is on, also far away.** The ruling lists names and the tint together; the faults say names hide what the layer shows. The layer was asked for, so it wins.
- **Ticks and crosses only in a search with a layer on.** The planner allowed thinned ticks closer in; the owner's ruling is newer and stricter. Crosses then come only close by, and never on Prices or Free.
- **The Prices tint ignores the player's money.** With it, a new player's whole city was red. The rating rule and its tests are unchanged; the tint asks the same rule without a money limit, and ticks in a search still use the money.
- **Free tints only what the player can pay.** Taken places have no colour, because almost the whole city would be red.
- **Price tags with a layer on** only for Prices and Free, and only close by. Those tags are what the layer is about.
- **The legend sentence says "No colour" where it said "Yellow".** The yellow tint is gone, so the old sentence would be untrue.
- **Job, contest and run-down pins** show close by, in the Jobs view, and at middle distance only on the player's own places. The game does not suggest places by itself.
- **Own places that would cover each other** keep one bubble; the others become a small gold dot until there is room.
- **A filter set in the list stays on when the map comes back**, so the map now shows it as a chip with a cross that turns it off (`city-filter-clear`). Jobs got a Done chip (`city-jobs-done`), because nothing on the map could end that view.
- **"Your property and the city" moved into More** with the same identifier. Search stays as the one list button.
- **Traffic's icon is the hourglass** (waiting). There is no road or car icon and design files belong to design-kit.
- **Dead street ends are left out of the drawing only.** The plan, the places and the server's city are the same.
- **Main roads and the railway are not extended past the plan's edge.** They would run through mountains and water that are drawn there.
## Package design-kit (25 Dec)

- The bar's fade colour comes from `LookPanel`, not only `LookPage`: Home and Group draw the same panel and had the same white strip.
- The colour is the panel as it looks over the page floor (`PlayerLook.ground`), not the see-through panel: a see-through fade would let text show under the bar.
- A look page hands its colours to the bar only while it is on screen, so a page opened on top of it is not tinted by it.
- The soft edge under the look page header appears only while scrolled, so the panel's rounded top is whole at rest.
- A screen background's stand-in uses that look's accent and panel colour from `look-tones.json`.
- Feedback uses a megaphone: `exclamationmark.bubble` is still a speech bubble.
- "Behind every screen" was also in one box event item and two season items. They are changed too, because the sentence was just as untrue there.
- Branches that only share the plan documents with this one were not merged: it would have pulled other teams' unfinished work into this package.
- Commit messages carry the model that wrote them, not the line quoted in the brief.

## 25 Dec, package map-plots

- Every place keeps its spot, size and id from the city plan, because the server lays out the same city. The room a building needs is found around its spot instead: the free ground up to the next lot, road, rail or shore. In tight streets the drawn lot may move, at most 1.9 cells, to reach free ground.
- One drawing scale for every building: 0.65 of the picture's own size. Why: it is the largest scale tried at which every building of every bundled city still fits its own ground without shrinking, and only about 5 homes in 100 lose their garden.
- A building that does not fit takes a smaller picture, never a shrunk one: a smaller home, then a smaller block with the same number of floors, then a slim glass house.
- A built lot is the picture's ground plus a yard, with cut corners, so it is not a perfect square. It is not turned with the street, because the pictures cannot turn. Empty plots stay turned and irregular.
- A home of up to 400 m2 and 2 floors is one house; anything larger or taller is a block of flats. Why: the city data has 900 m2 homes with up to 11 floors, and no villa picture is true for those.
- A one-floor home gets a one-floor picture. There is none in the European set, so the Nordic cottage is used there.
- The tests ask that the ground of one building never covers the middle of another. A tall building in front can still hide part of one behind it: that is the viewing angle, not a plot fault.
- "Never see-through" won over "a building in front of a free plot fades". The faded flag stays; it now only drops the shadow and the sign.
- Free view: one thin blue outline (the free-building blue) for plots and buildings alike.
- Under zoom 0.2 a building is a roofed block, not its picture: drawing thousands of small pictures would make the overview slow.
- Paved squares inside the city plan keep their place but are a smaller paved centre on a lawn.
- An unbuilt landmark site that touches water has no ground slab. This includes the bridge site on a river; its name and its tap stay.
- The sea runs on past the scene by moving its two outer corners only. The shoreline and every plot stay the same, and a test holds both.
- A building site is drawn smaller to fit its irregular plot. It is the one picture that is scaled to its ground.
