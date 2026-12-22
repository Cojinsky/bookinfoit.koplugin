-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic catalogue responses; known filename patterns from device tests.
-- Run from bookinfoit.koplugin/. No network or user files are accessed.
local P=dofile("providers.lua")
local I=dofile("identity.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,part) assert(tostring(s):find(part,1,true),tostring(s)) end
local function nojson() error("unexpected JSON") end
local parent="/fictional/Fumetti/Nick Raider/"
local first=parent.."Nick Raider 001 - La vittima senza nome (1988).cbz"
local second=parent.."Nick Raider 002 - Il mistero della mano tagliata (1988).cbz"
local t1,a1,n1=I.normalize(first,"La vittima senza nome","Claudio Nizzi & Gustavo Trigo",{},P)
local t2,a2,n2=I.normalize(second,"Il mistero della mano tagliata","Claudio Nizzi & Jose Eduardo Caramuta",{},P)
eq(t1,"Nick Raider # 1 | La vittima senza nome [1988]")
eq(t2,"Nick Raider # 2 | Il mistero della mano tagliata [1988]")
eq(a1,"Claudio Nizzi & Gustavo Trigo");eq(a2,"Claudio Nizzi & Jose Eduardo Caramuta")
has(n1,"collana e numero");assert(n2)
print("PASS: episode-only titles recover distinct Nick Raider series/issue/year without changing authors")
local generic="/fictional/Fumetti/Altra serie 012 - Un nuovo caso.cbz"
eq(I.normalize(generic,"  UN nuovo   caso ","Ada Rossi",{},P),"Altra serie # 12 | Un nuovo caso")
eq(I.normalize("/fictional/Fumetti/Altra serie 12 - Un nuovo caso (2011).cbr","Un nuovo caso","Ada Rossi",{},P),"Altra serie # 12 | Un nuovo caso [2011]")
eq(I.normalize("/fictional/Fumetti/Altra_serie_012_Un_nuovo_caso_SBE_2026_02_28_c2c_A63.cbz","Un nuovo caso","Ada Rossi",{},P),"Altra serie # 12 | Un nuovo caso (Sergio Bonelli Editore)")
print("PASS: general structured filename support, not specific to one comic or author; archive date excluded")
local xml=I.xml("<ComicInfo><Title>La vittima senza nome</Title><Series>Nick Raider</Series><Number>001</Number><Writer>Claudio Nizzi</Writer></ComicInfo>",P)
eq(I.normalize(first,"La vittima senza nome",a1,xml,P),t1)
eq(I.normalize(first,"La vittima senza nome",a1,{series="Nick Raider",number="1",title="Nick Raider # 1 | La vittima senza nome"},P),t1)
print("PASS: consistent ComicInfo title, series and padded number support recovery")
for _,bad in ipairs({{series="Nick Raider (II)"},{number="2"},{number="1.5"},{title="La vittima senza nome - Ristampa"}}) do
    local old,author,note=I.normalize(first,"La vittima senza nome",a1,bad,P)
    eq(old,"La vittima senza nome");eq(author,a1);has(note,"non concordano")
end
print("PASS: contradictory ComicInfo prevents filename-derived enrichment")
for _,localtitle in ipairs({"La vittima", "La vittima senza nome: Ristampa","Nick Raider # 2 | La vittima senza nome", "Titolo personalizzato"}) do
    eq(I.normalize(first,localtitle,a1,{},P),localtitle)
end
eq(I.normalize("/fictional/Fumetti/Altra serie 12 - Un nuovo caso.cbz","Un nuovo caso","",{},P),"Un nuovo caso")
eq(I.normalize("/fictional/Fumetti/Altra serie 012 - Un nuovo caso (2026) By xyz!.cbz","Un nuovo caso","",{},P),"Un nuovo caso")
eq(I.normalize("/fictional/Libri/Altra serie 012 - Un nuovo caso (2011).epub","Un nuovo caso","",{},P),"Un nuovo caso")
eq(I.normalize("/fictional/Manga/Oh, Mia Dea! 02.cbz","Oh, Mia Dea! 02","",{},P),"Oh, Mia Dea! vol. 2")
print("PASS: mismatched, explicitly qualified, ambiguous, novel and manga identities are not altered by the new rule")
local base="https://www.comicsbox.it"
local index=base.."/serieitaliane?l=N"
local series=base.."/serie/NICKRAIDER"
local url1,url2=base.."/albo/NICKRAIDER_001",base.."/albo/NICKRAIDER_002"
local plot1="Trama sintetica di prova, distinta e volutamente inventata, che descrive una prima avventura e il ritorno di un personaggio nella città natale."
local plot2="Seconda trama sintetica di prova, distinta dalla precedente, in cui un personaggio viaggia verso un paese lontano e incontra nuovi amici."
local function html(t,m,plot,y)
    local artist=t==t1 and "Gustavo Trigo" or "Jose Eduardo Caramuta"
    return '<h1>'..P.cleanComicTitle(t)..'</h1><p>Sergio Bonelli Editore '..m..' '..(y or 1988)..'</p><p>Nick Raider</p><p><a href="/autore/nizzi">Claudio Nizzi</a> (script) <a href="/autore/artist">'..artist..'</a> (art)</p><p>'..plot..'</p><p>96 pagine</p>' 
end
local pages={[index]='<tr><td><a href="/serie/NICKRAIDER">Nick Raider</a></td></tr>',
    [series]='<a href="/albo/NICKRAIDER_001">1</a><a href="/albo/NICKRAIDER_002">2</a>',
    [url1]=html(t1,"Giugno",plot1),[url2]=html(t2,"Luglio",plot2)}
local function discover(t,author)
    local calls={}
    local r=P.lookup({title=t,author=author,comic=true,skip_google=true,native_rating_search=true},function(u)
        calls[#calls+1]=u
        if pages[u] then return pages[u] end
        return nil,"HTTP 404"
    end,nojson)
    return r,calls
end
local r1,c1=discover(t1,a1)
local r2,c2=discover(t2,a2)
for _,c in ipairs({c1,c2}) do eq(c[1],index);eq(c[2],series);assert(not table.concat(c," "):find("duckduckgo",1,true)) end
eq(c1[3],url1);eq(c2[3],url2)
eq(r1.comic_identity_url,url1);eq(r2.comic_identity_url,url2)
eq(r1.description,plot1);eq(r2.description,plot2);assert(r1.description~=r2.description)
eq(r1.comic_edition.date,"1988-06");eq(r2.comic_edition.date,"1988-07")
eq(r1.rating,nil);eq(r2.rating,nil)
print("PASS: automatic alphabetical catalogue identifies both issues, distinct plots and dates, no search engine or fabricated rating")
assert(not P.comicsPage(pages[url2],P.cleanComicTitle(t1),"Claudio Nizzi",t1))
assert(not P.comicsPage(html(t1,"Giugno",plot1,2021),P.cleanComicTitle(t1),"Claudio Nizzi",t1))
assert(not P.comicsPage(pages[url1]:gsub("La vittima senza nome","Un altro episodio"),P.cleanComicTitle(t1),"Claudio Nizzi",t1))
print("PASS: wrong issue, editorial year and episode rejected")
-- Same real KOReader plugin open path; no on-device/network writes.
local displayed,searches=0,0
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]={show=function()end}
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function()return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return false end,runWhenOnline=function()error("offline cache must not connect") end}
local Plugin=dofile("./main.lua")
local entries={[first]=r1,[second]=r2}
local instance=setmetatable({entries=entries,auto_attempted={},show=function(_,f,r) eq(r,entries[f]);displayed=displayed+1 end,
    search=function()searches=searches+1 end,queryPreference=function()end},{__index=Plugin})
instance:open(first);instance:open(second);eq(displayed,2);eq(searches,0)
eq(entries[first].description,plot1);eq(entries[second].description,plot2)
print("PASS: two verified issue caches reopen separately offline, without search or Wi-Fi")
local old={title="La vittima senza nome",author=a1}
local q=instance:queryFrom(first,old)
assert(not q.explicit_query);eq(I.normalize(first,q.title,q.author,{},P),t1)
local manual={title="Nick Raider # 1",author=a1,anime_url=url1,explicit_query=true}
instance.queryPreference=function()return manual end
local m=instance:queryFrom(first,old)
eq(m.title,manual.title);eq(m.anime_url,url1);assert(m.explicit_query)
assert(m~=manual)
print("PASS: old automatic query can recover on refresh; stored manual title/URL are preserved")
