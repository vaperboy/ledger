# Rule choices made without the owner

## 25 Dec, package staff-facts

- Pay: the rule is unchanged (short by more than 10 % of the city wage against city wage x (0.7 + skill/160), perks counted). The screens now show that skill figure ("people this good get X") and colour by the same test, because the flat city average alone contradicted the mood.
- NOT changed, for the owner: the game's own setup hire pays 1.02 times the asking wage and the person can be Unhappy about pay at once.
- Price setting (owner choice still open): with a manager, the manager keeps setting prices even when someone holds the market advisor duty. With an advisor and no manager, no price moves on its own (as before); the price page and the duty row now say so.
- Courses: "a course is not offered to someone at the top skill" is applied at skill 100 (Pay is disabled, nothing can be gained). At 5 of 5 below 100 the choice stays and the screen says there is little to gain, because the course still improves their work.
- Duties: only words changed. Whether Accountant and Cleaner should differ, or the accountant should help with tax audits instead of safety checks, is for the owner.
- Raise date: kept under a new key "rw", written by the raise paths. In an older save a raise is read from the mood clock only when it is later than the hiring week.
- One back control: the header arrow goes back one step (ManagerPage pattern) and each step has its own header title. The "Profile" link is no longer drawn, so its spoken label "Back to the profile" is gone too: MBScreen.swift has no label option and belongs to design-kit.
- Fault 12 layout (course opening in place), fault 47 (grouped contract page), fault 9 nesting of Full report: wait for an owner picture.
