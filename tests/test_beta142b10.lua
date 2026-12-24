-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic catalogue contents; filename/identity and edition date based on Kindle test.
local P,I=dofile("providers.lua"),dofile("identity.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,needle) assert(tostring(s):find(needle,1,true),tostring(s)) end
local function nojson() error("unexpected JSON") end
local raw="Nathan Never 425 - I Cybernauti"
local clean="Nathan Never # 425 | I Cybernauti"
local expected=clean.." [2026-10]"
local folder="/fictional/Fumetti/NATHAN NEVER/"
local native=raw.." (Ottobre 2026)"
for _,suffix in ipairs({" (Ottobre 2026)"," (OTTOBRE 2026)"," (ottobre 2026)"," (10/2026)"," [2026-10]"," (2026-10)"," [Ottobre 2026]"}) do
    local candidate=P.comicFilename(raw..suffix);eq(candidate,expected);eq(P.cleanComicTitle(candidate),clean)
    eq(P.cleanComicTitle(raw..suffix),raw)
end
eq(P.comicFilename(raw.." (2026)"),clean.." [2026]")
eq(P.comicFilename(clean.." (Ottobre 2026)"),expected)
eq(P.comicFilename(raw.." (2/2026)"),clean.." [2026-02]")
for m,name in ipairs({"gennaio","febbraio","marzo","aprile","maggio","giugno","luglio","agosto","settembre","ottobre","novembre","dicembre"}) do
    eq(P.comicFilename(raw.." ("..name.." 2026)"),clean.." [2026-"..string.format("%02d",m).."]")
end
print("PASS: named Italian months, case, numeric month/year, ISO and year-only normalize to exact issue/episode and retained date hint")
for _,bad in ipairs({" (Oct 2026)"," (Ottobre 202)"," (Ottobre 2101)"," (13/2026)"," (00/2026)"," [2026-13]"," (Ristampa 2026)"," (Ottobre 2026) (Novembre 2026)"}) do
    local q=raw..bad
    eq(P.comicFilename(q),q);eq(P.cleanComicTitle(q),q)
end
for _,title in ipairs({"1984 - Romanzo (2026)","Un racconto (Ottobre 2026)","Un titolo (2026)","Serie 425 - Episodio (edizione speciale)"}) do
    eq(P.comicFilename(title),title);eq(P.cleanComicTitle(title),title)
end
eq(P.comicFilename(raw.." (2026) By Moby"),clean.." [2026]")
eq(P.comicFilename(raw.." (2026) By Moby!"),raw.." (2026) By Moby!")
local ambiguous=raw.." [2026-10] [2026-11]"
eq(P.cleanComicTitle(ambiguous),ambiguous)
local ambiguousResult=P.lookup({title=ambiguous,author="",comic=true},function()error("ambiguous dates must not query")end,nojson)
eq(ambiguousResult.description,nil);has(ambiguousResult.notes[1],"più date")
print("PASS: invalid dates, unknown qualifiers, conflicting dates and unnumbered titles remain untouched; legacy scan-credit pattern preserved")
local file=folder..native..".cbz"
eq(I.normalize(file,native,"",{},P),expected)
eq(I.normalize(file,"I Cybernauti","",{},P),expected)
eq(I.normalize(file,raw,"",{},P),expected)
eq(I.normalize(file,clean,"",{},P),expected)
eq(I.normalize(file,raw,"Michele Medda",{series="Nathan Never",number="425",title=raw},P),expected)
eq(I.normalize(file,raw,"",{series="Nathan Never",number="424"},P),raw)
eq(I.normalize(file,raw,"",{series="Altra serie",number="425"},P),raw)
eq(I.normalize(file,raw,"",{title="Altro episodio",number="425"},P),raw)
eq(I.normalize(file,"Nathan Never 424 - I Cybernauti","",{},P),"Nathan Never 424 - I Cybernauti")
eq(I.normalize(file,raw.." (Novembre 2026)","",{},P),raw.." (Novembre 2026)")
eq(I.normalize("/fictional/Libri/"..native..".epub",native,"",{},P),native)
eq(I.normalize("/fictional/Manga/"..native..".cbz",native,"",{},P),native)
print("PASS: full and short metadata titles recover date only with exact identity; local conflicts, explicit qualifiers, novels and manga preserved")
local base="https://www.comicsbox.it"
local series=base.."/serie/NATHNEVER"
local url=base.."/albo/NATHNEVER_425"
local plot="Una trama fittizia di prova, con un personaggio che torna nella sua città e ritrova gli amici della sua infanzia dopo molti anni."
local html='<h1>'..clean..'</h1><p>Sergio Bonelli Editore Ottobre 2026</p><p>Nathan Never</p><p><a href="/autore/scrittore">Michele Medda</a> (script)</p><p>'..plot..'</p><p>96 pagine</p>'
local function lookup(t,fixture)
    local calls={}
    local r=P.lookup({title=t,author="",comic=true,native_rating_search=true},function(u)
        calls[#calls+1]=u
        if u==series then return '<a href="/albo/NATHNEVER_001">1</a><a href="/albo/NATHNEVER_424">424</a>' end
        if u==url then return fixture end
        if u:find("duckduckgo",1,true) then return nil,"HTTP 202" end
        error("unexpected provider: "..u)
    end,nojson)
    eq(calls[1],series);eq(calls[2],url)
    return r,calls
end
for _,t in ipairs({expected,native,raw.." (10/2026)",raw.." [2026-10]",clean.." [2026]"}) do
    local r,calls=lookup(t,html)
    eq(r.comic_identity_url,url);eq(r.display_title,clean);eq(r.author,"Michele Medda");eq(r.description,plot);eq(r.rating,nil)
    eq(r.comic_edition.publisher,"Sergio Bonelli Editore");eq(r.comic_edition.date,"2026-10");eq(#calls,2)
end
print("PASS: actual provider orchestration discovers issue 425 outside catalogue page, verifies title/author/publication date with two GETs and no fabricated rating")
for _,bad in ipairs({
    html:gsub("# 425","# 424"),html:gsub("I Cybernauti","Un altro episodio"),
    html:gsub("Ottobre","Novembre"),html:gsub("2026","2025"),
    html:gsub("Sergio Bonelli Editore Ottobre 2026","Sergio Bonelli Editore"),
    (html:gsub("Sergio Bonelli Editore Ottobre 2026","Dati mancanti. Note: Ottobre 2026 123"))
}) do
    local p,reason=P.comicsPage(bad,clean,"",expected)
    assert(not p,"unexpected accepted fixture: "..bad.." / "..tostring(reason))
    local r=lookup(expected,bad)
    eq(r.comic_identity_url,nil);eq(r.description,nil);eq(r.rating,nil)
    has(table.concat(r.notes,"\n"),"edizione non verificata")
end
print("PASS: wrong issue/subtitle/month/year or absent/unparseable editorial date rejected; generic sources not used to substitute an edition")
-- The real page must provide the date; an unknown publisher is not invented.
local p=assert(P.comicsPage(html:gsub("Sergio Bonelli Editore","Editore Sconosciuto"),clean,"",expected))
eq(p.edition.date,"2026-10");eq(p.edition.publisher,nil)
local annual=assert(P.comicsPage(html:gsub("Ottobre","Novembre"),clean,"",clean.." [2026]"))
eq(annual.edition.date,"2026-11")
print("PASS: actual source supplies month for year-only query; unknown publisher remains absent")
-- Verify actual KOReader offline open semantics against a newly stored result.
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]={show=function()end}
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function()return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return false end,runWhenOnline=function()error("offline cache must not connect")end}
local Plugin=dofile("./main.lua")
local r=lookup(expected,html)
local manual={title=raw,author="",explicit_query=true,anime_url=url}
local entries={[file]=r}
local displays=0
local obj=setmetatable({entries=entries,auto_attempted={},show=function(_,f,data,_,access)
    eq(f,file);eq(data,r);eq(access,"cache");displays=displays+1
end,search=function()error("offline cache must not search")end,queryPreference=function()return manual end},{__index=Plugin})
obj:open(file);eq(displays,1)
local q=obj:queryFrom(file,r);eq(q.title,raw);eq(q.anime_url,url);assert(q.explicit_query);assert(q~=manual)
eq(entries[file],r)
print("PASS: real offline-open uses newly verified result and leaves stored manual query, original path and cache intact")
