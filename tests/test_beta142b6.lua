-- SPDX-License-Identifier: GPL-3.0-only
-- Minimized HTML based on the observed #119 catalogue page; labels and
-- bibliographic facts only. Other variants are synthetic adversarial fixtures.
local P=dofile("providers.lua")
local A=dofile("anthology.lua")
local V=dofile("presentation.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function has(s,p) assert(tostring(s):find(p,1,true),tostring(s)) end
local title="Paperino Mese # 119 (Disney Italia) [1990-05]"
local q=assert(A.identify(P,title))
local groupURL="https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P"
local issueURL="https://www.collezionismofumetti.com/fumetti.php?idx=26108"
local independent="https://www.losiarnaldo.com/arnaldo/fumetti/Disney/Paperino/Paperino_Mese.php"
local ind=A.inducksURL(119)
local group='<h3 class="panel-title">SUPER ALMANACCO PAPERINO&nbsp;PAPERINO MESE</h3><a href="/fumetti.php?idx=26107">118</a><a href="/fumetti.php?idx=26108">119</a><a class="btn btn-default btn-sm" href="/fumetti.php?idx=26108">119</a><a href="/fumetti.php?idx=26109">120</a>'
local function row(label,value)
    return '<div class="row storia_row">\n  <div class="col-sm-3">'..label..'</div>\n  <div class="col-sm-9 storia_cell">&nbsp;'..value..'</div>\n </div>'
end
local issue='<h3 class="panel-title">SUPER ALMANACCO PAPERINO&nbsp;<b>n.119</b></h3><h4>SUPER ALMANACCO PAPERINO  n.119</h4>'..
    row("PERCORSO",'<b><i><a href="/fumetti.php?idx=5">FUMETTI ITALIANI DOPOGUERRA</a></i>&nbsp;<i><a href="/fumetti.php?idx=4">Disney</a></i>&nbsp;<b><a href="/fumetti.php?idx=18944">SUPER ALMANACCO PAPERINO</a></b>&nbsp;<i><a href="/fumetti.php?idx=26055">PAPERINO MESE</a></i></b>')..
    row("DATA","<b> Maggio  1990</b>")..row("EDITORE","<b>Walt Disney Company Italia</b>")..row("PAGINE","<b>292</b>")..'<h4>STORIE</h4><div>COPERTINA</div>'
local challenge='<title>Making sure you\'re not a bot!</title><div>Anubis</div><p>Loading...</p>'
local gallery='<div>Paperino Mese N. 118 - Aprile 1990</div><div>Paperino Mese N. 119 - Maggio 1990</div><div>Paperino Mese N. 120 - Giugno 1990</div>'
eq(A.collezionismoLink(P,group,q),issueURL)
assert(not A.collezionismoLink(P,group..'<a href="/fumetti.php?idx=77777">119</a>',q))
assert(not A.collezionismoLink(P,group:gsub("/fumetti.php%?idx=26108","https://example.invalid/fumetti.php?idx=26108"),q))
assert(not A.collezionismoLink(P,group:gsub("PAPERINO MESE","ALTRA COLLANA"),q))
assert(not A.collezionismoLink(P,group:gsub(">119<",">120<"),q))
print("PASS: real-layout numbered issue link discovered dynamically, duplicate identical link allowed, distinct/foreign/wrong links rejected")
local ed,err=A.collezionismoIssue(P,issue,q)
assert(ed,err);eq(ed.issue_number,119);eq(ed.date,"1990-05");eq(ed.publisher,"Walt Disney Company Italia");eq(ed.pages,292)
assert(not A.collezionismoIssue(P,issue:gsub("n%.119","n.120"),q))
assert(not A.collezionismoIssue(P,issue:gsub("Maggio  1990","Giugno 1990"),q))
assert(not A.collezionismoIssue(P,issue:gsub("idx=26055","idx=26056"),q))
assert(not A.collezionismoIssue(P,issue:gsub("Walt Disney Company Italia","Panini Comics"),q))
assert(not A.collezionismoIssue(P,issue..row("DATA","<b>Giugno 1990</b>"),q))
assert(not A.collezionismoIssue(P,"<script>"..issue.."</script>",q))
print("PASS: live-layout exact heading, issue group breadcrumb, date, explicit publisher and page count; wrong issue/date/group/publisher or conflicting fields rejected")
local e=assert(A.collezionismoIssue(P,issue:gsub("292","abc"),q));eq(e.pages,nil)
e=assert(A.collezionismoIssue(P,issue:gsub("Walt Disney Company Italia",""),q));eq(e.publisher,nil)
print("PASS: missing editorial values are not invented")
local function query(fixtures,t)
    local urls={}
    local r=P.lookup({title=t or title,author="",comic=true},function(u)
        urls[#urls+1]=u;return fixtures[u] or nil,fixtures[u] and nil or "HTTP 404"
    end,function()error("unexpected JSON")end)
    eq(r.rating,nil);eq(r.description,nil);eq(r.author,"")
    return r,urls
end
local r,urls=query({[groupURL]=group,[issueURL]=issue,[ind]=challenge})
eq(#urls,3);eq(urls[3],issueURL);assert(V.anthologyVerified(r));eq(r.anthology_identity_url,issueURL)
has(V.editorial(r),"EDITORE • Walt Disney Company Italia");has(V.editorial(r),"DATA • 05/1990");has(V.editorial(r),"PAGINE • 292")
eq(r.anthology_index,nil);has(V.anthologyIndex(r),"non verificato")
has(table.concat(r.notes,"\n"),"verifica anti-bot (Anubis)")
has(table.concat(r.notes,"\n"),"intestazione ricevuta: SUPER ALMANACCO PAPERINO n.119")
print("PASS: full lookup survives Anubis, obtains verified issue metadata with three GETs, does not treat cover as story or fabricate plot/rating")
local cached=r.anthology_edition.issue_number;r.anthology_edition.issue_number=118;assert(not V.anthologyVerified(r));r.anthology_edition.issue_number=cached
r.anthology_identity_url="https://example.invalid/fumetti.php?idx=26108";assert(not V.anthologyVerified(r))
print("PASS: detail cache requires exact issue number and pinned source URL")
e=assert(A.losi(P,gallery,q));eq(e.date,"1990-05");eq(e.publisher,nil)
assert(not A.losi(P,gallery:gsub("Maggio 1990","Maggio 1991"),q))
assert(not A.losi(P,gallery:gsub("119","120"),q))
assert(not A.losi(P,gallery..'<p>Paperino Mese N. 119 - Giugno 1990</p>',q))
assert(not A.losi(P,gallery:gsub("Maggio 1990","Maggio 199"),q))
r,urls=query({[ind]=challenge,[independent]=gallery,[groupURL]=group})
eq(#urls,4);eq(urls[4],independent);assert(V.anthologyVerified(r));eq(r.anthology_source,"Archivio Losi Arnaldo");eq(r.anthology_edition.pages,nil);eq(r.anthology_edition.publisher,nil)
print("PASS: independent archive fallback for exact caption; adjacent, incomplete and conflicting dates rejected; date-only provenance")
local sample='<h1>Italia: Paperino Mese n. 119</h1><p>Data di pubblicazione: 1990-05-01</p><table><tr><th>Codice</th><th>Titolo</th></tr><tr><td><a href="story.php?c=ABC">ABC</a></td><td>Storia sintetica</td></tr></table>'
r,urls=query({[groupURL]=group,[issueURL]=issue,[ind]=sample})
assert(V.anthologyVerified(r));eq(r.anthology_index[1],"Storia sintetica");eq(r.anthology_index_url,ind);eq(#urls,3)
r=query({[groupURL]=group,[issueURL]=issue,[ind]=sample:gsub("1990%-05","1990-06")},"Paperino Mese # 119")
assert(not V.anthologyVerified(r));eq(r.anthology_index,nil)
print("PASS: verified INDUCKS index remains separate; conflicting sources fail closed")
-- Real plugin method: error cooldown and same-query offline preservation.
local UI={show=function()end}
local connected,wake,displayed,searches=false,0,0,0
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function(_,mode)return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return connected end,runWhenOnline=function()wake=wake+1 end}
package.loaded["json"]={decode=function()error("unexpected JSON")end}
local fixtures={[groupURL]=group,[issueURL]=issue,[ind]=challenge}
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
    hardcoverToken=function()error("supplemental Hardcover lookup on anthology")end},
    {__index=plugin})
local file="/fictional/Fumetti/Disney/Paperino_mese_119_Disney_1990_05_c2c_SyntheticScan1963_Example.cbr"
local function book()return {title=title,author="",comic=true,identity_checked=true,force_refresh=true}end
local saved=instance:perform(file,book());eq(saved,entry);eq(#calls,3);assert(V.anthologyVerified(saved));eq(saved.anthology_identity_url,issueURL)
instance:open(file);eq(displayed,1);eq(wake,0);eq(searches,0);eq(#calls,3)
connected=true;instance:open(file);eq(displayed,2);eq(searches,0);eq(#calls,3)
fixtures={}
local refreshed=instance:perform(file,book());assert(V.anthologyVerified(refreshed));eq(refreshed.anthology_identity_url,issueURL);eq(refreshed.anthology_edition.issue_number,119);eq(refreshed.anthology_edition.pages,292)
for i=4,#calls do assert(calls[i]~=ind) end
has(table.concat(refreshed.notes,"\n"),"pausa dopo limite di accesso")
print("PASS: real plugin persists verified issue; offline/online reopen zero new requests, no Wi-Fi wake; failed refresh preserves cache and respects source cooldown")
