; The serialize.lua roadmap: the data ROADMAP.md is generated from.
; Data, never evaluated. Edit this file, then
; regenerate ROADMAP.md with the roadmap tool (github.com/mas-bandwidth/nova-tools/tools/roadmap):
;   roadmap --file docs/roadmap.sexp --out ROADMAP.md
; Never edit ROADMAP.md by hand. Created 2026-10-27 for the work left open when the port moved to
; standard 2.1. The U-rules and their follow-up clarifications landed in test/uniform;
; the rulings on U6, U9 and U15 landed next in test/u9, closing
; u9-reject-checked-only. Landed work is in git, so their items are gone from here.
(roadmap "v1"
 :title "serialize.lua roadmap"
 :text "Planned work for serialize.lua. The port keeps every uniform rule U1 to U16 of IMPLEMENTING.md as vendored from the reference at 0ecb1471b012cd55120243ea31bb47b68393d73c (format 2.1, library release v2.3.0), as the reference's 2.1.1 rulings on U6, U9 and U15 read them: write and measure misuse traps (error()) in every run and never latches, and serialize.copyString is carried. Each is proved in test/uniform and test/u9. No work is open; a rule the reference adds or tightens later lands here first. Landed work is in git."

 :groups
 (
 )

 :items
 (
 ))
