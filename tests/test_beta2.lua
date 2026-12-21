-- SPDX-License-Identifier: GPL-3.0-only
-- Run from bookinfoit.koplugin/. All data and network responses are simulated.
local P=dofile("providers.lua")
local HC=dofile("hardcover_read.lua")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end
local function nojson() error("unexpected JSON") end
local function has(s,needle) assert(tostring(s):find(needle,1,true),tostring(s)) end
local calls=0
local r=P.lookup({title="Titolo di esempio",author="Ada Rossi",skip_google=true},function(url)
    has(url,"duckduckgo.com");calls=calls+1;return nil,"HTTP 202"
end,nojson)
eq(calls,1);assert(r.ddg_limited_at);has(r.ddg_limited_reason,"HTTP 202")
local notes=table.concat(r.notes,"\n")
has(notes,"risposta non utilizzabile");has(notes,"altre richieste sospese");assert(not notes:find("anti-bot",1,true))
local r2=P.lookup({title="Altro esempio",author="Ada Rossi",skip_google=true,skip_ddg=true,ddg_limited_reason=r.ddg_limited_reason},function() error("cooldown must prevent another query") end,nojson)
has(table.concat(r2.notes,"\n"),"HTTP 202")
print("PASS: DDG HTTP 202 shared cooldown and diagnostic, no repeated search-engine requests")
calls=0
local p,u,why=P.nativeRating("Goodreads","Titolo di esempio","Ada Rossi",function()
    calls=calls+1;return nil,"HTTP 202"
end,nojson)
eq(calls,1);eq(p,nil);eq(u,nil);has(why,"HTTP 202");assert(not why:find("anti-bot",1,true))
print("PASS: Goodreads HTTP 202 stops discovery and does not fabricate a rating")
local title="Serie di esempio # 4 | Il titolo"
local synopsis="Una storia inventata per il test, con un personaggio che torna nella sua città e ritrova gli amici della sua infanzia."
local html='<h1>'..title..'</h1><p>Sergio Bonelli Editore Agosto 2026</p><p>Serie di esempio</p><p><a href="/autore/ada">Ada Rossi</a> (script)</p><p>'..synopsis..'</p><p>24 pagine</p>'
local parsed,err=P.comicsPage(html,title,"Ada Rossi")
assert(parsed,err);eq(parsed.edition.publisher,"Sergio Bonelli Editore");eq(parsed.edition.date,"2026-08");eq(parsed.description,synopsis)
assert(not P.comicsPage(html,title,"Ada Rossi",title.." [2025]"))
assert(not P.comicsPage(html,title,"Ada Rossi",title.." (Panini Comics) [2026-08]"))
parsed=P.comicsPage(html:gsub("Sergio Bonelli Editore","Un testo non riconosciuto"),title,"Ada Rossi")
assert(parsed and not parsed.edition)
print("PASS: source publisher/date without filename hints; unknown publisher and conflicting hints not promoted")
eq(HC.responseError("200","0"),nil)
has(HC.responseError("000","60"),"certificato TLS")
has(HC.responseError("000","28"),"tempo massimo")
has(HC.responseError("000","6"),"DNS")
has(HC.responseError("429","22"),"HTTP 429")
has(HC.responseError("401","22"),"autenticazione")
has(HC.responseError("202","0"),"HTTP 202")
assert(HC.responseError("200","18"))
assert(HC.responseError(nil,nil))
print("PASS: Hardcover distinct redacted HTTP, TLS and connection diagnoses")
-- Simulate actual curl invocation / status parser (no network or real token).
local open,popen,tmpname,remove,execute=io.open,io.popen,os.tmpname,os.remove,os.execute
local cmd,output,auth,removed
local fakefs={attributes=function(path) if path=="/usr/bin/curl" then return "file" end end,mkdir=function()return true end,rmdir=function() end}
io.open=function(path,mode)
    if path:match("/response$") then return {read=function(_,limit)eq(limit,1048577);return "json" end,close=function()end} end
    return {write=function(_,value)if path:match("/auth$") then auth=value end end,close=function()end}
end
os.tmpname=function()return "/tmp/fictional-biit-test" end
os.remove=function()removed=(removed or 0)+1 end
os.execute=function()return 0 end
io.popen=function(command)cmd=command;return {read=function(_,n)eq(n,128);return output end,close=function()end}end
local req=HC.client("synthetic-token",{encode=function()return "{}" end,decode=function()return {data={ok=true}} end},fakefs)
output="BIIT_HTTP:200 BIIT_EXIT:0";assert(req("query",{}).ok)
has(auth,"synthetic-token");assert(not cmd:find("synthetic-token",1,true));has(cmd,"--proto =https");assert(not cmd:find("--insecure",1,true));assert(not cmd:find("--location",1,true))
output="BIIT_HTTP:429 BIIT_EXIT:22";local result,error_message=req("query",{});eq(result,nil);has(error_message,"HTTP 429")
output="BIIT_HTTP:000 BIIT_EXIT:60";result,error_message=req("query",{});eq(result,nil);has(error_message,"certificato TLS")
eq(removed,12)
io.open,io.popen,os.tmpname,os.remove,os.execute=open,popen,tmpname,remove,execute
print("PASS: Hardcover transport reports real status, token excluded from argv, TLS retained and temporary files cleaned")
-- UI: confirm before invoking KOReader's network manager; cached display does not invoke it.
local last,connected,wake,cached_show= nil,false,0,0
local UI={show=function(_,x)last=x end,close=function()end,scheduleIn=function(_,_,fn)fn()end}
for _,m in ipairs({"datastorage","luasettings","ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[m]={} end
for _,m in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[m]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["libs/libkoreader-lfs"]={attributes=function()return "file" end}
package.loaded["ui/network/manager"]={isConnected=function()return connected end,runWhenOnline=function(_,fn)wake=wake+1;fn()end}
package.loaded["json"]={}
local plugin=dofile("./main.lua")
local file="/fictional/library/sample.epub"
local cached={title="Sample",author="Ada Rossi",description="Test",rating=4,count=2}
local instance=setmetatable({entries={[file]=cached},auto_attempted={},getCached=function()return cached end,show=function(_,f,data)eq(data,cached);cached_show=cached_show+1 end,queryFrom=function()return {title="Sample",author="Ada Rossi"} end,hardcoverToken=function()return "invalid token" end,perform=function()return cached end,refreshLibrary=function()end},{__index=plugin})
instance:open(file);eq(cached_show,1);eq(wake,0)
instance:checkHardcover(file,cached);eq(wake,0);eq(last.ok_text,"Connetti");eq(last.cancel_text,"Annulla")
-- Cancellation never triggers the callback.
if last.cancel_callback then last.cancel_callback() end
eq(wake,0);eq(instance.entries[file],cached)
instance:checkHardcover(file,cached);last.ok_callback();eq(wake,1);eq(instance.entries[file],cached)
connected=true;instance:checkHardcover(file,cached);eq(wake,2)
print("PASS: cache offline, Hardcover confirmation/cancel and direct connected action")
connected=false;local closed=0
instance:search(file,{title="Sample"},nil,function()closed=closed+1 end)
eq(wake,2);eq(closed,0);eq(cached_show,1);eq(last.cancel_text,"Annulla")
if last.cancel_callback then last.cancel_callback() end
eq(closed,0);eq(wake,2)
instance:search(file,{title="Sample"},nil,function()closed=closed+1 end);last.ok_callback()
eq(wake,3);eq(closed,1);eq(cached_show,2);eq(instance.entries[file],cached)
print("PASS: Aggiorna keeps previous panel open until consent/network callback")
