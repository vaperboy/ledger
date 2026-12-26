# Characters from parts (night job, 26 Dec 2026)

## Built
- Composer: `native/Engine/Sources/CharacterArt`, a Swift port of `avatar2/tools/compose.py`. Drawings packed by `native/tools/art/character_pack.py` into `Resources/Content/art/character`.
- One composer and one cache (`Design/CharacterPictures.swift`) behind `HalfBodyAvatar`, `AvatarHead` and the player card still. The old composer, the drawn-in-code fallback and the 585 old pictures are removed.
- Old faces and hairstyles map to the new people and styles from SET.json. Ids, ownership and the look code are unchanged, so nothing owned changes.
- Mood: smile on a day with more profit than every stored day (up to 30, at least 8), proud on the day of or after a net worth milestone and on the new rank popup, worried while the money trouble screen applies, calm otherwise. Shown on the Home face and the rank popup. The day report shows no character.
- My look has a fourth choice, Extras: trimmed beard (male bodies), 3 glasses, 5 hats and caps, 2 scarves, all free, and 6 work hats. One per kind, Take off removes it. Work hats are earned and cannot be traded.
- Sizes: 8.2 MB of drawings added, 5.1 MB of old pictures removed, net 3.0 MB.

## Proof
- `CharacterArtTests` (Linux, 12 tests, passed): stacking order, hair colours and placement numbers for all 18 people against `reference.json` from compose.py; every old id resolves; mood and work hat rules.
- 18 full characters composed by the Swift code against compose.py: mean colour difference 1.3 to 3.7 of 255 at 0.75 and 1.3 to 3.5 at 0.25.
- Mac: see the run numbers in the final report. `CharacterPictureTests` compares 8 characters drawn by the app with the reference pictures.

## Not done
- The 29 hats, masks, glasses and necklaces for gold (Store and boxes) are not offered. They need a new item kind, server catalogue rows, a migration with SQL test and trading; none of that was written. Their drawings are packed. Necklaces are therefore not wearable yet.
- About 70 outfits have no new drawing. Owners keep them and see the closest drawn outfit, labelled "New drawing coming" in My look. They are not offered for gold in the app; boxes, rank and level rewards and server deals can still give them.
- Load time and memory were not measured on a phone. On this Linux machine a character takes 0.05 s at head size and up to 0.6 s at the largest size.

## Choices to confirm
- Worn extras are saved beside the 4-part look code (`wr=` in the shared code), so older builds still read the look. SET.json suggested putting them inside the code.
- Work hat: a company of that trade open at least 4 weeks with reputation 55 or more. Clinic means dental, physio or vet; farm means farm or vineyard. Once earned it stays.
- Free extras are the common items in SET.json.
- The tab is named Extras.
- My look shows more of the space above the head, so tall hats and hair are not cut; the figure area is a little taller.
- Trimmed beard only on male bodies.
