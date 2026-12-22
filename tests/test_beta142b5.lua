-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic fixtures based on publicly indexed bibliographic field labels.
local P=dofile("providers.lua")
local A=dofile("anthology.lua")
local V=dofile("presentation.lua")
local I=dofile("identity.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,p) assert(tostring(s):find(p,1,true),tostring(s)) end
local file="/fictional/Fumetti/Disney/Paperino_mese_119_Disney_1990_05_c2c_SyntheticScan1963_Example.cbr"
local expected="Paperino Mese # 119 (Disney Italia) [1990-05]"
local t,a,n=I.normalize(file,"Paperino mese 119 Disney 1990 05 c2c SyntheticScan1963 Example","",{},P)
eq(t,expected);eq(a,"");has(n,"scheda da verificare")
eq(P.cleanComicTitle(t),"Paperino Mese # 119")
eq(I.normalize(file,"Paperino Mese # 119","",{},P),expected)
print("PASS: structured Disney CBR filename, scan credits omitted, local short title restores hints")
local other="Topolino_1234_Disney_1990_05_scan_someone"
eq(P.comicFilename(other),"Topolino # 1234 (Disney Italia) [1990-05]")
eq(P.comicFilename("Paperino_mese_119_Disney_1990_55_c2c_credit"),"Paperino_mese_119_Disney_1990_55_c2c_credit")
eq(P.comicFilename("Paperino_mese_119_Disney_1990_05_altro"),"Paperino_mese_119_Disney_1990_05_altro")
eq(I.normalize(file,"Altro titolo","",{series="Diversa",number="119"},P),"Altro titolo")
assert(I.normalize(file,"Paperino mese 119 Disney 1990 05 c2c SyntheticScan1963 Example","",{series="Paperino Mese",number="118"},P)~=expected)
print("PASS: other Disney names normalize only for known technical markers and valid month; ComicInfo conflict rejected")
local q=A.identify(P,t)
eq(q.number,119);eq(q.year,"1990");eq(q.month,"05")
eq(A.identify(P,"Super Almanacco Paperino # 119").title,"Paperino Mese # 119")
assert(not A.identify(P,"Paperino # 119"))
assert(not A.identify(P,"Paperino Mese # 119 | Altro albo"))
assert(not A.identify(P,"Paperino Mese # 97"))
assert(not A.identify(P,"Paperino Mese # 171"))
assert(not A.identify(P,"Paperino Mese # 119 (Panini Comics)"))
eq(A.inducksURL(119),"https://inducks.org/issue.php?c=it%2FPM++119")
eq(A.inducksURL(98),"https://inducks.org/issue.php?c=it%2FPM+++98")
print("PASS: exact historical aliases and bounded issue range; different publication, subtitle, publisher rejected")
local cat="https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P"
local ind=A.inducksURL(119)
local row=function(num,month,pages) return '<table><tr><td>NUMERO</td><td>'..num..'</td><td>DATA</td><td>'..month..'</td><td>PREZZO DI COPERTINA</td><td> L. 3800 </td><td>DIMENSIONI</td><td> </td><td>PAGINE</td><td>'..pages..'</td></tr></table>' end
local html='<h3>SUPER ALMANACCO PAPERINO&nbsp;PAPERINO MESE</h3><div>FUMETTI ITALIANI DOPOGUERRA <a>Disney</a> SUPER ALMANACCO PAPERINO</div>'..row(118,"Aprile 1990",999)..row(119,"Maggio 1990",292)..row(120,"Giugno 1990",111)
local ed,err=A.collezionismo(P,html,q)
assert(ed,err);eq(ed.date,"1990-05");eq(ed.pages,292);eq(ed.publisher,nil)
assert(not A.collezionismo(P,html:gsub("Maggio 1990","Maggio 1991"),q))
assert(not A.collezionismo(P,html:gsub("Maggio 1990","Giugno 1990"),q))
assert(not A.collezionismo(P,html:gsub("119","120"),q))
assert(not A.collezionismo(P,html..row(119,"Maggio 1990",292),q))
assert(not A.collezionismo(P,html:gsub("PAPERINO MESE","ALTRA SERIE"),q))
print("PASS: catalogue isolates exact numbered block, checks month/year, rejects duplicate or wrong series and adjacent issues")
local sample='<h1>Italia: Paperino Mese # 119</h1><p>Data di pubblicazione: 1990-05-01</p><table><tr><th>Codice</th><th>Titolo</th></tr><tr><td><a href="story.php?c=ABC">ABC</a></td><td>Una storia fittizia A</td></tr><tr><td><a href="story.php?c=DEF">DEF</a></td><td>Una storia fittizia B</td></tr><tr><td><a href="story.php?c=GHI">GHI</a></td><td>Copertina</td></tr></table><a href="story.php?c=JKL">Altra storia fuori indice</a>'
local d,stories=A.inducks(P,sample,q)
assert(d,stories);eq(d.date,"1990-05");eq(#stories,2)
assert(not A.inducks(P,sample:gsub("# 119","# 120"),q))
assert(not A.inducks(P,sample:gsub("1990%-05","1990-06"),q))
assert(not A.inducks(P,"<script>"..sample.."</script>",q))
local e,unknown=A.inducks(P,sample:gsub("<th>Titolo</th>","<th>Altro</th>"),q)
assert(e);eq(#unknown,0)
print("PASS: experimental INDUCKS parser requires exact issue/date, explicitly labelled table and story rows; cover, unrelated links, unknown markup excluded")
local function query(title,fixtures,expectedCalls)
    local urls={}
    local r=P.lookup({title=title,author="",comic=true},function(u)
        urls[#urls+1]=u
        if fixtures[u] then return fixtures[u] end
        return nil,"HTTP 404"
    end,function() error("unexpected JSON") end)
    eq(#urls,expectedCalls or 2);eq(urls[1],ind);eq(urls[2],cat)
    eq(r.rating,nil);eq(r.description,nil);eq(r.author,"")
    return r
end
local r=query(t,{[cat]=html,[ind]=sample})
eq(r.display_title,"Paperino Mese # 119");assert(V.anthologyVerified(r))
has(V.editorial(r),"DATA • 05/1990");has(V.editorial(r),"PAGINE • 292");has(V.editorial(r),"FONTE • Collezionismo Fumetti")
has(V.anthologyIndex(r),"Una storia fittizia A");has(V.anthologyIndex(r),"Fonte: INDUCKS")
has(V.plotText(r),"Albo antologico")
print("PASS: combined verified bibliography and separate story index; no synthetic rating, author, or description; only two GET calls")
local fallback=query(t,{[cat]=html})
assert(V.anthologyVerified(fallback));eq(fallback.anthology_index,nil);has(V.anthologyIndex(fallback),"non verificato")
local primary=query(t,{[ind]=sample})
assert(V.anthologyVerified(primary));eq(primary.anthology_edition.publisher,nil);eq(primary.anthology_source,"INDUCKS")
local fail=query(t,{},3)
assert(not V.anthologyVerified(fail));eq(fail.display_title,nil);eq(V.editorial(fail),nil)
local conflict=query("Paperino Mese # 119",{[cat]=html,[ind]=sample:gsub("1990%-05","1990-06")})
assert(not V.anthologyVerified(conflict));eq(conflict.anthology_index,nil)
print("PASS: single-source fallbacks and total failure; conflicting catalogues refuse identity and index")
r.anthology_identity_url="https://example.invalid/"
assert(not V.anthologyVerified(r));eq(V.editorial(r),nil);has(V.anthologyIndex(r),"non verificato")
print("PASS: cached source validation, no untrusted catalogue URL or false story index")
-- Real plugin method, with simulated KOReader and injected bounded GET.
local UI={show=function()end}
local connected,wake,displayed,searches= false,0,0,0
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function(_,mode)return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return connected end,runWhenOnline=function()wake=wake+1 end}
package.loaded["json"]={decode=function()error("unexpected JSON")end}
local fixtures={[cat]=html,[ind]=sample}
local real=dofile
local getcalls=0
dofile=function(path)
    if path:match("/transport%.lua$") then return {new=function()return function(u)
        getcalls=getcalls+1
        if fixtures[u] then return fixtures[u] end
        return nil,"HTTP 404"
    end end} end
    return real(path)
end
local plugin=dofile("./main.lua")
dofile=real
local entry
local instance=setmetatable({entries={},auto_attempted={},public_post=function()error("unexpected POST")end,
    store=function(self,f,r) self.entries[f]=r;entry=r end,
    show=function(_,f,data)eq(data,entry);displayed=displayed+1 end,
    search=function()searches=searches+1 end,manualQuery=function()end,
    hardcoverToken=function()error("supplemental Hardcover lookup on anthology")end},
    {__index=plugin})
local function book()return {title=expected,author="",comic=true,identity_checked=true}end
local saved=instance:perform(file,book());eq(saved,entry);eq(getcalls,2);assert(V.anthologyVerified(saved));eq(#saved.anthology_index,2)
instance:open(file);eq(displayed,1);eq(wake,0);eq(searches,0)
connected=true;instance:open(file);eq(displayed,2);eq(searches,0)
print("PASS: real perform saves verified partial anthology, skips book enrichment, reopens offline and online without any new request")
fixtures={}
local refreshed=instance:perform(file,book());assert(V.anthologyVerified(refreshed));eq(refreshed.display_title,saved.display_title);eq(refreshed.anthology_identity_url,saved.anthology_identity_url);eq(refreshed.anthology_edition.date,"1990-05");eq(#refreshed.anthology_index,2)
eq(refreshed.description,nil);eq(getcalls,5)
print("PASS: same-query failed refresh preserves whole verified cache including scalar source/title and index")
