# Characters from parts (night job, 26 Dec 2026)

## Plan
1. `native/Engine/Sources/CharacterArt`: pure Swift port of `avatar2/tools/compose.py` (same stacking, anchors, colours), plus old look to new look mapping. Testable on Linux.
2. `native/tools/art/character_pack.py`: crop, scale and compress the drawn layers into `Resources/Content/art/character`.
3. App: one composer and one cache behind the existing `HalfBodyAvatar` and `AvatarHead`; delete the old composer, the layered fallback and the old avatar art.
4. Moods from real results on Home and the day report.
5. Head items: free ones and earned work hats in My look; items that need the server stay hidden.
6. Parity check against reference numbers and pictures, one Mac compile, screenshots.
