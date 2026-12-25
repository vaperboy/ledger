# Rule choices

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
