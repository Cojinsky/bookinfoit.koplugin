-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic XML and catalogue fixtures. No real network or user archives.
local P=dofile("providers.lua")
local I=dofile("identity.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,part) assert(tostring(s):find(part,1,true),tostring(s)) end
local function nojson() error("unexpected JSON") end
local folder="/fictional/Fumetti/NICK RAIDER/"
local episode="Lo strangolatore di Manhattan"
local stem="Nick Raider 003 - "..episode.." (1988)"
local file=folder.."ø"..stem..".cbz"
local author="Claudio Nizzi & Eugenio Fiorentini, Giuseppe Sgattoni"
local expected="Nick Raider # 3 | "..episode.." [1988]"
local xml=I.xml("<ComicInfo><Title>"..episode.."</Title><Series>Nick Raider</Series><Number>3</Number><Year>1988</Year><Writer>Claudio Nizzi</Writer></ComicInfo>",P)
local t,a,n=I.normalize(file,episode,author,xml,P)
eq(t,expected);eq(a,author);has(n,"prefisso iniziale");has(n,"cartella concordano");has(n,"scheda da verificare")
eq(I.normalize(folder..stem..".cbz",episode,author,xml,P),expected)
print("PASS: prefixed Nick Raider issue and unprefixed counterpart recover same verified search candidate, retain local author")
local alt="/fictional/Fumetti/ALTRA SERIE/Ø Altra serie 012 - Un nuovo caso (2011).cbr"
eq(I.normalize(alt,"Un nuovo caso","Ada Rossi",{title="Un nuovo caso",series="Altra serie",number="012"},P),"Altra serie # 12 | Un nuovo caso [2011]")
print("PASS: generic upper-case prefix and whitespace, CBR, padded number and year, no series-specific rule")
for _,bad in ipairs({
    {title=episode,series="Nick Raider",number="2"},
    {title="Un altro episodio",series="Nick Raider",number="3"},
    {title=episode,series="Nick Raider (II)",number="3"},
    {title=episode,series="Nick Raider",number="3.1"},
    {title=episode,series="Nick Raider"},
    {title=episode,number="3"},
    {series="Nick Raider",number="3"},
    {}
}) do
    local badt,bada=I.normalize(file,episode,author,bad,P)
    assert(badt~=expected);eq(bada,author)
end
eq(I.normalize(file:gsub("NICK RAIDER","ALTRA SERIE"),episode,author,xml,P),episode)
eq(I.normalize(file,"Altro titolo",author,xml,P),"Altro titolo")
print("PASS: conflicting or missing identity fields, folder or local title reject prefix recovery")
for _,prefix in ipairs({"A","øø","Øø","0","øX","øNick "}) do
    local other=folder..prefix..stem..".cbz"
    eq(I.normalize(other,episode,author,xml,P),episode)
end
local real="/fictional/Fumetti/Ø Altro/Ø Altro 003 - Un nuovo caso (2011).cbz"
local genuine=I.normalize(real,"Un nuovo caso","Ada Rossi",{series="Ø Altro",number="3",title="Un nuovo caso"},P)
eq(genuine,"Ø Altro # 3 | Un nuovo caso [2011]")
print("PASS: no arbitrary stripping, repeated markers or removal of a genuine series initial")
local base="https://www.comicsbox.it"
local index=base.."/serieitaliane?l=N"
local series=base.."/serie/NICKRAIDER"
local url=base.."/albo/NICKRAIDER_003"
local plot="Una trama sintetica di prova, con un personaggio che torna in città e ritrova gli amici della sua infanzia dopo una lunga assenza."
local html='<h1>Nick Raider # 3 | '..episode..'</h1><p>Sergio Bonelli Editore Agosto 1988</p><p>Nick Raider</p><p><a href="/autore/nizzi">Claudio Nizzi</a> (script) <a href="/autore/artist">Eugenio Fiorentini, Giuseppe Sgattoni</a> (art)</p><p>'..plot..'</p><p>96 pagine</p>'
local requests={}
local r=P.lookup({title=t,author=a,comic=true,skip_google=true,native_rating_search=true},function(u)
    requests[#requests+1]=u
    if u==index then return '<tr><td><a href="/serie/NICKRAIDER">Nick Raider</a></td></tr>' end
    if u==series then return '<a href="/albo/NICKRAIDER_001">1</a><a href="/albo/NICKRAIDER_003">3</a>' end
    if u==url then return html end
    return nil,"HTTP 404"
end,nojson)
eq(requests[1],index);eq(requests[2],series);eq(requests[3],url)
assert(not table.concat(requests," "):find("duckduckgo",1,true))
eq(r.comic_identity_url,url);eq(r.description,plot);eq(r.comic_edition.date,"1988-08");eq(r.rating,nil)
print("PASS: corrected candidate resolves exact third issue, publisher/date/plot, without search-engine discovery")
assert(not P.comicsPage(html:gsub("# 3","# 2"),P.cleanComicTitle(t),a,t))
assert(not P.comicsPage(html:gsub("Agosto 1988","Agosto 2021"),P.cleanComicTitle(t),a,t))
assert(not P.comicsPage(html:gsub(episode,"Un altro albo"),P.cleanComicTitle(t),a,t))
print("PASS: remote mismatch still rejected for issue, year and subtitle after prefix recovery")
