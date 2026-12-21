-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic display fixtures only. Run from the plugin directory.
local V=dofile("presentation.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local url="https://www.comicsbox.it/albo/EXAMPLE_474"
local source="FONTE • ComicsBox"
local function render(p,d)
    return V.editorial({comic_identity_url=url,comic_edition={publisher=p,date=d}})
end
eq(render("Editore di esempio","2026-02"),"EDITORE • Editore di esempio\nDATA • 02/2026\n"..source)
print("PASS: verified publisher, month/year and source displayed with consistent bullet labels")
eq(render("Editore di esempio",nil),"EDITORE • Editore di esempio\n"..source)
eq(render(nil,"1989"),"DATA • 1989\n"..source)
eq(render("", "2026-02"),"DATA • 02/2026\n"..source)
print("PASS: missing fields omitted, year-only precision preserved")
eq(render(nil,"2026-13"),nil)
eq(render(nil,"2026-02-28"),nil)
eq(render(nil,nil),nil)
eq(V.editorial({comic_identity_url="https://example.org/albo/EXAMPLE_474",comic_edition={publisher="Editore di esempio",date="2026-02"}}),nil)
eq(V.editorial({comic_edition={publisher="Editore di esempio",date="2026-02"}}),nil)
print("PASS: invalid dates and unverified edition fields are not displayed")
