-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic archive names and catalogue fixtures. Run from plugin folder.
local P=dofile("providers.lua")
local I=dofile("identity.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local raw="Serie_di_esempio_474_Istantanee_di_fantasia_SBE_2026_02_28_c2c_A63"
local title="Serie di esempio # 474 | Istantanee di fantasia"
local expected=title.." (Sergio Bonelli Editore)"
local file="/fictional/Fumetti/"..raw..".cbz"
local t,n=P.comicFilename(raw)
eq(t,expected);assert(n);eq(P.cleanComicTitle(t),title)
local series,issue,episode=P.comicIssue(P.cleanComicTitle(t))
eq(series,"Serie di esempio");eq(issue,474);eq(episode,"Istantanee di fantasia")
eq(P.comicFilename(raw:gsub("_A63$","")),expected)
print("PASS: structured underscore filename preserves exact issue and subtitle")
local nt,na,nn=I.normalize(file,raw,"",{},P)
eq(nt,expected);eq(na,"");assert(nn)
eq(I.normalize(file,title,"Ada Rossi",{},P),expected)
local mt,ma=I.normalize(file,"A different metadata title","Ada Rossi",{},P)
eq(mt,"A different metadata title");eq(ma,"Ada Rossi")
print("PASS: archive identity preserves explicit title and author")
for _,bad in ipairs({raw:gsub("_SBE_","_UNKNOWN_"),raw:gsub("_c2c_","_story_"),raw:gsub("_02_28_","_02_30_"),raw:gsub("_A63$","_unknown"),"Serie_di_esempio_474_Istantanee_di_fantasia"}) do
    eq(P.comicFilename(bad),bad)
end
print("PASS: unknown and invalid technical signatures left unchanged")
local synopsis="Una storia inventata per il test, con un personaggio che torna nella sua città e ritrova gli amici della sua infanzia."
local html='<h1>'..title..'</h1><p>Sergio Bonelli Editore Marzo 2026</p><p>Serie di esempio</p><p><a href="/autore/ada">Ada Rossi</a> (script)</p><p>'..synopsis..'</p><p>24 pagine</p>'
local detail="https://www.comicsbox.it/albo/EXAMPLE_474"
local r=P.lookup({title=expected,author="",comic=true,cached_comic_identity_url=detail,skip_ddg=true,skip_google=true},function(u)
    if u==detail then return html end
    return nil,"HTTP 404"
end,function()error("unexpected JSON")end)
eq(r.comic_identity_url,detail);eq(r.description,synopsis)
eq(r.comic_edition.date,"2026-03");eq(r.comic_edition.publisher,"Sergio Bonelli Editore")
eq(r.rating,nil)
print("PASS: verified source determines edition date, not archive date")
assert(not P.comicsPage(html:gsub("# 474","# 475"),title,"",expected))
assert(not P.comicsPage(html:gsub("Istantanee di fantasia","Un altro episodio"),title,"",expected))
assert(not P.comicsPage(html:gsub("Sergio Bonelli Editore","Acme Comics"),title,"",expected))
print("PASS: wrong issue, subtitle and publisher rejected")
local requests={}
local cold=P.lookup({title=nt,author="",comic=true,skip_ddg=true,skip_google=true},function(u)
    requests[#requests+1]=u
    if u=="https://www.comicsbox.it/serieitaliane?l=S" then return '<tr><td><a href="/serie/EXAMPLE">Serie di esempio</a></td></tr>' end
    if u=="https://www.comicsbox.it/serie/EXAMPLE" then return '<a href="/albo/EXAMPLE_474">474</a>' end
    if u==detail then return html end
    return nil,"HTTP 404"
end,function()error("unexpected JSON")end)
eq(requests[1],"https://www.comicsbox.it/serieitaliane?l=S")
eq(requests[2],"https://www.comicsbox.it/serie/EXAMPLE");eq(requests[3],detail)
eq(cold.comic_identity_url,detail);eq(cold.description,synopsis)
print("PASS: structured archive discovery resolves exact alphabetical series and issue")
