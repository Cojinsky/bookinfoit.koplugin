-- SPDX-License-Identifier: GPL-3.0-only
-- Minimized HTML reproduces the observed public catalogue/card structures.
-- All story titles and credits below are synthetic; no copied story lists.
local P,A,V=dofile("providers.lua"),dofile("anthology.lua"),dofile("presentation.lua")
local unpack=table.unpack or unpack
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,p) assert(tostring(s):find(p,1,true),tostring(s)) end
local function query(title,fixtures)
    local urls={}
    local r=P.lookup({title=title,author="",comic=true},function(u)
        urls[#urls+1]=u;return fixtures[u] or nil,fixtures[u] and nil or "HTTP 404"
    end,function()error("unexpected JSON")end)
    eq(r.rating,nil);eq(r.description,nil);eq(r.author,"")
    return r,urls
end
local robot='<title>Controllo se sei un robot...</title>'
assert(A.challenge(robot));assert(A.challenge('<h1>CONTROLLO SE SEI UN ROBOT...</h1>'))
assert(not A.challenge('<h4>Storia: controllo se sei un robot</h4>'))
print("PASS: localized Italian challenge recognized, ordinary story text not treated as challenge")
local function row(label,value)
    return '<div class="row storia_row"><div class="col-sm-3">'..label..'</div><div class="col-sm-9 storia_cell">&nbsp;'..value..'</div></div>'
end
local function panel(id,title,writer,artist)
    return '<div class="panel-heading story-panel-heading" data-story-target="#pnl_'..id..'"><h4><a data-toggle="collapse" data-parent="#accordion" name="'..id..'" href="#pnl_'..id..'"><b>'..title..'</b></a></h4></div><div id="pnl_'..id..'" class="panel-collapse collapse" data-parent="#accordion">'..
    row("Disegni o Matite",artist and '<a href="/autori.php?IDXA=7">'..artist..'</a>' or "")..
    row("Testi o Sceneggiatura",writer and '<a href="/autori.php?IDXA=8">'..writer..'</a>' or "")..'</div>'
end
local panels='<div class="panel-group " id="accordion">'..panel(1,"COPERTINA","Not Writer","Cover Artist")..panel(2,"Storia A","Autore A","Disegnatore A")..panel(3,"Storia B",nil,"Disegnatore B")..'</div><h4>Altri dati</h4><a href="#pnl_8">Not story</a>'
local t,c=A.collezStories(P,panels)
eq(#t,2);eq(t[1],"Storia A");eq(t[2],"Storia B");eq(c[1].writer,"Autore A");eq(c[1].artist,"Disegnatore A");eq(c[2].writer,nil);eq(c[2].artist,"Disegnatore B")
eq(#A.collezStories(P,panels:gsub('id="pnl_2"','id="pnl_20"')),1)
eq(#A.collezStories(P,panels:gsub('id="accordion"','id="other"')),0)
print("PASS: issue accordion isolates titles and role-specific credits, ignores cover/unrelated or mismatched panels")
local base="https://www.collezionismofumetti.com/fumetti.php?idx="
local pm="Paperino Mese # 119 (Disney Italia) [1990-05]"
local group='<h3>SUPER ALMANACCO PAPERINO PAPERINO MESE</h3><a href="/fumetti.php?idx=26108">119</a>'
local issue='<h3>SUPER ALMANACCO PAPERINO n.119</h3>'..row("PERCORSO",'<a href="/fumetti.php?idx=26055">PAPERINO MESE</a>')..row("DATA","Maggio 1990")..row("EDITORE","Walt Disney Company Italia")..row("PAGINE","292")..panels
local r,urls=query(pm,{[A.inducksURL(119)]=robot,[base.."26055&l=P"]=group,[base.."26108"]=issue})
eq(#urls,3);assert(V.anthologyVerified(r));eq(V.anthologyIndexSource(r),"Collezionismo Fumetti");eq(#r.anthology_index,2)
has(V.anthologyIndex(r),"Testi: Autore A");has(V.anthologyIndex(r),"Disegni: Disegnatore A");has(V.content(r),"INDICE DELLE STORIE")
assert(not V.anthologyIndex(r):find("Cover Artist",1,true))
r.anthology_index_url=base.."26109";eq(V.anthologyIndexSource(r),nil)
print("PASS: verified alternate Paperino index and source provenance; no index if cache URL mismatches")
local cases={
 {"I Grandi Classici Disney",12,26265,"I GRANDI CLASSICI DISNEY (nn. 1/99)","I GRANDI CLASSICI DISNEY","Luglio 1984","1984-07"},
 {"Zio Paperone",15,375,"ZIO PAPERONE (nn. 15/99)","ZIO PAPERONE","Gennaio 1990","1990-01"},
 {"Topolino",100,335,"TOPOLINO libretto (nn. 100/199)","TOPOLINO libretto","15 Gennaio 1956","1956-01"},
}
for _,x in ipairs(cases) do
    local name,num,g,h,heading,d,iso=unpack(x)
    local title=name.." # "..num.." ["..iso.."]"
    local q=assert(A.identify(P,title));eq(q.group,g)
    local group='<h3>'..h..'</h3><a href="/fumetti.php?idx=777">'..num..'</a>'
    local issue='<h3>'..heading..' n.'..num..'</h3>'..row("PERCORSO",'<a href="/fumetti.php?idx='..g..'">intervallo</a>')..row("DATA",d)..row("EDITORE","Arnoldo Mondadori Editore")..row("PAGINE","384 + 4 (Cop.)")..panels
    local r,urls=query(title,{[base..g]=group,[base.."777"]=issue})
    eq(#urls,2);assert(V.anthologyVerified(r));eq(r.anthology_edition.date,iso);eq(r.anthology_edition.pages,nil);eq(#r.anthology_index,2)
    assert(not A.otherIssue(P,issue:gsub("idx="..g,"idx=99999"),q))
    assert(not A.otherIssue(P,issue:gsub("n%."..num,"n.999"),q))
    assert(not A.otherIssue(P,issue:gsub("%d%d%d%d</div>","2019</div>"),q))
    assert(not A.otherGroup(P,group..'<a href="/fumetti.php?idx=778">'..num..'</a>',q))
end
print("PASS: three historical series resolved by numbered group link; strict group, number, date, missing/ambiguous pages")
r,urls=query("Zio Paperone # 15",{});eq(#urls,0);assert(r.anthology);assert(not V.anthologyVerified(r))
r,urls=query("Topolino # 1234 [1990-05]",{});eq(#urls,0);assert(r.anthology)
assert(not A.identify(P,"Topolino # 5 (Ristampa) [1950]"))
print("PASS: historical issue without year or outside supported range does not query generic catalogs")
local official="https://www.topolino.it/topolino/3668/"
local function card(t,w,a)
    return '<div class="col-12 col-sm-6 col-lg-4 mb-5"><h6>'..t..'</h6><p class="pt-4 subheading__small"><span class="subheading">Storia di: </span><a href="/autore/a"><u>'..w..'</u></a><br><span class="subheading">Disegni di: </span><a href="/autore/b"><u>'..a..'</u></a></p></div>'
end
local one=card("Episodio fittizio A","Autore X","Disegnatore Y")
local officialHtml='<div class="subheading mt-4">11 marzo 2026</div><h1 data-title="Topolino n. 3668">Topolino n. 3668</h1><h3><span data-title="le storie di questo numero">le storie di questo numero</span></h3>'..one..one..card("Episodio fittizio B","Autore Z","Disegnatore P")..'<h3>gli autori di questo numero</h3>'..card("Non e una storia","Autore Q","Disegnatore R")
r,urls=query("Topolino # 3668 [2026-03]",{[official]=officialHtml})
eq(#urls,1);assert(V.anthologyVerified(r));eq(V.anthologyIndexSource(r),"Topolino (sito ufficiale)");eq(#r.anthology_index,2);eq(r.anthology_index_credits[1].writer,"Autore X");eq(r.anthology_index_credits[1].artist,"Disegnatore Y");eq(r.anthology_edition.publisher,nil)
local q=A.identify(P,"Topolino # 3668 [2026-03]")
assert(not A.topolino(P,officialHtml:gsub("3668","3669"),q))
assert(not A.topolino(P,officialHtml:gsub("marzo","aprile"),q))
r.anthology_identity_url=official:gsub("3668","3669");assert(not V.anthologyVerified(r))
print("PASS: official Topolino exact issue/date, separate story section and deduplication; no inferred publisher; wrong source rejected")
-- Verify actual main.lua refresh/cache/connection path using fake transport.
local UI={show=function()end}
local connected,wake,displayed,searches=false,0,0,0
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function(_,mode)return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return connected end,runWhenOnline=function()wake=wake+1 end}
package.loaded["json"]={decode=function()error("unexpected JSON")end}
local fixtures={[A.inducksURL(119)]=robot,[base.."26055&l=P"]=group,[base.."26108"]=issue}
local real=dofile
local calls={}
dofile=function(path)
    if path:match("/transport%.lua$") then return {new=function()return function(u)
        calls[#calls+1]=u;return fixtures[u] or nil,fixtures[u] and nil or "HTTP 404"
    end end} end
    return real(path)
end
local plugin=dofile("./main.lua");dofile=real
local entry
local instance=setmetatable({entries={},auto_attempted={},public_post=function()error("unexpected POST")end,
    store=function(self,f,r) self.entries[f]=r;entry=r end,
    show=function(_,f,data)eq(data,entry);displayed=displayed+1 end,
    search=function()searches=searches+1 end,manualQuery=function()end,
    hardcoverToken=function()error("supplemental Hardcover lookup on anthology")end},{__index=plugin})
local file="/fictional/Fumetti/Disney/Paperino_mese_119_Disney_1990_05_c2c_example.cbr"
local function book()return {title=pm,author="",comic=true,identity_checked=true,force_refresh=true}end
local saved=instance:perform(file,book());eq(saved,entry);eq(#calls,3);eq(V.anthologyIndexSource(saved),"Collezionismo Fumetti")
instance:open(file);eq(displayed,1);eq(wake,0);eq(searches,0);eq(#calls,3)
fixtures={}
local refreshed=instance:perform(file,book());eq(V.anthologyIndexSource(refreshed),"Collezionismo Fumetti");eq(refreshed.anthology_index_credits[1].writer,"Autore A")
for i=4,#calls do assert(calls[i]~=A.inducksURL(119)) end
has(table.concat(refreshed.notes,"\n"),"pausa dopo limite di accesso")
print("PASS: actual plugin localized challenge cooldown, cached index/credits reopen offline, failed refresh preserves verified data")
