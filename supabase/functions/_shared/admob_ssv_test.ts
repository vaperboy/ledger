import { ownAdUnit } from "./admob_ssv.ts";

Deno.test("a reward counts only when its ad unit is one of the allowed units", () => {
  if (!ownAdUnit("9022681069", "9022681069")) throw new Error("own unit refused");
  if (!ownAdUnit("222", " 111 , 222 ")) throw new Error("listed unit refused");
});

Deno.test("another ad unit, a part of one or an empty one does not count", () => {
  for (const unit of ["1234567890", "902268106", "90226810690", "9022681069,111", " ", ""]) {
    if (ownAdUnit(unit, "9022681069,111,")) throw new Error(`accepted ${JSON.stringify(unit)}`);
  }
  if (ownAdUnit("", "") || ownAdUnit("9022681069", "")) throw new Error("accepted with no allowed unit");
});
