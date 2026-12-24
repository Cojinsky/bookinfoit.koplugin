-- SPDX-License-Identifier: GPL-3.0-only
-- Local synthetic files/settings; no real user data, no network.
local M=dofile("cache_migration.lua")
local function eq(a,b) assert(M.equal(a,b),tostring(a).." ~= "..tostring(b)) end
local function has(s,needle) assert(s:find(needle,1,true),needle.." missing: "..s) end
local function lacks(s,needle) assert(not s:find(needle,1,true),needle.." unexpectedly present") end
local src,dst="/mnt/us/documents","/mnt/us/Libri"
local rel="Fumetti/øAlbo 003.cbz"
local old,new=src.."/"..rel,dst.."/"..rel
local missing=src.."/missing.epub"
local conflict=src.."/conflict.cbz"
local oldpresent=src.."/present.pdf"
local nodes={[src]="directory",[dst]="directory",[dst.."/Fumetti"]="directory",[new]="file",
    [dst.."/conflict.cbz"]="file",[oldpresent]="file",[dst.."/present.pdf"]="file"}
local fs={symlinkattributes=function(p)
    if nodes[p] then return nodes[p] end
    return nil,"missing",2
end}
fs.attributes=fs.symlinkattributes
local cache={title="Synthetic",description="Test only",author="Autore",at=123,get_stats={requests=4,hits=1,seconds=5},notes={"Synthetic old search"}}
local entries={[old]=cache,[missing]={title="Missing"},[conflict]={title="Old"},[dst.."/conflict.cbz"]={title="New"},[oldpresent]={title="Present"}}
local manual={[old]={title="Synthetic",explicit_query=true,anime_url="https://example.invalid/private-query"}}
local automatic={}
local owner={entries=entries,cache={data={entries=entries}},options={data={manual_queries=manual,automatic_queries=automatic,hardcover_token="synthetic-secret"}},migration={data={}}}
local writes=0
local function save(store,data) writes=writes+1;store.data=data end
local plan=assert(M.plan(assert(M.maps(owner)),src,dst,fs))
eq(plan.found,4);eq(plan.ready,1);eq(plan.missing,1);eq(plan.conflict,1);eq(plan.source_present,1);eq(#plan.rows,4)
local details=M.planDetails(plan)
has(details,rel);has(details,"File assenti nella destinazione (1)");has(details,"missing.epub");has(details,"Conflitti (1)");has(details,"present.pdf")
lacks(details,"private-query");eq(writes,0)
print("PASS: named preview groups cover all associations with exact case/Unicode; only paths and statuses, no data writes")
assert(M.apply(owner,plan,fs,save));eq(writes,4)
local report=assert(M.report(owner,fs));has(report,"ESITO STORICO DELL'ANALISI");has(report,"Associazioni copiate (1)")
has(report,src);has(report,dst);has(report,"SITUAZIONE ATTUALE");has(report,"Già presenti (1)")
has(report,"ricerca manuale");lacks(report,"private-query");lacks(report,"synthetic-secret");lacks(report,"Test only");eq(writes,4)
-- Move one originally absent file after migration: current changes, historical remains.
nodes[dst.."/missing.epub"]="file"
report=assert(M.report(owner,fs))
has(report,"File assenti nella destinazione (1)");has(report,"File assenti nella destinazione (0)")
has(report,"Da copiare (1)");eq(writes,4)
print("PASS: persistent historical report distinguishes later filesystem changes, keeps all disposition categories and never prints content or credentials")
-- Reconstruct an existing Beta.8 journal. Rows were never stored, so explicitly
-- report current missing files without attributing them to the historical run.
owner.migration.data.last.rows=nil
report=assert(M.report(owner,fs));has(report,"Registro Beta.8");lacks(report,"ESITO STORICO");has(report,"SITUAZIONE ATTUALE")
has(report,rel);has(report,"Da copiare (1)");eq(writes,4)
local a,b,c=M.origin(owner,new,owner.entries[new]);eq(a,old);eq(b,new);eq(c,true)
local modified={title="New title"};a,b,c=M.origin(owner,new,modified);eq(a,old);eq(c,false)
eq(M.origin(owner,old,cache),nil)
owner.migration.data.last.phase="pending";eq(M.origin(owner,new,cache),nil);has(assert(M.report(owner,fs)),"Registro incompleto")
owner.migration.data.last.phase="undone";eq(M.origin(owner,new,cache),nil);has(assert(M.report(owner,fs)),"Ripristino registrato")
owner.migration.data.last.phase="complete"
print("PASS: legacy Beta.8 journal remains readable and migration provenance is exact; changed records and pending/undone journals are not claimed as original copies")
-- UI stubs execute the real main.lua's open/search/show/diagnostics callbacks.
local UI={last=nil,show=function(self,obj)self.last=obj end,close=function()end,scheduleIn=function(_,_,cb)cb()end}
local onlineCalls=0
for _,name in ipairs({"ui/event","apps/filemanager/filemanagerbookinfo"}) do package.loaded[name]={} end
package.loaded["logger"]={warn=function()end}
package.loaded["docsettings"]={findCustomMetadataFile=function()return nil end}
for _,name in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[name]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["ui/network/manager"]={isConnected=function()return false end,runWhenOnline=function(_,cb)onlineCalls=onlineCalls+1;cb()end}
package.loaded["datastorage"]={getSettingsDir=function()return "/fake" end}
package.loaded["luasettings"]={open=function()return owner.migration end}
package.loaded["libs/libkoreader-lfs"]=fs
local Plugin=dofile("./main.lua")
owner.auto_attempted={};owner.ui={};owner.registerBookAction=function()end;owner.registerBookshelfTokens=function()end;owner.refreshLibrary=function()end
setmetatable(owner,{__index=Plugin})
local function diagnosticButton()
    for _,row in ipairs(UI.last.buttons_table) do
        for _,button in ipairs(row) do if button.text=="Fonti e diagnostica" then button.callback();return UI.last.text end end
    end
    error("diagnostic button missing")
end
owner:open(new)
local diag=diagnosticButton()
has(diag,"Cache locale — nessuna nuova richiesta Internet");has(diag,"Cache migrata: copia identica");has(diag,"Percorso originale: "..old);has(diag,"Percorso nuovo: "..new)
has(diag,"Statistiche ricerca registrata");has(diag,"4 richieste GET");has(diag,"Trama nei metadati KOReader: non salvata");eq(onlineCalls,0);eq(writes,4)
owner.entries[new]={title="Refreshed",description="New"}
owner:open(new)
diag=diagnosticButton();has(diag,"scheda attuale è diversa");lacks(diag,"Cache migrata: copia identica")
print("PASS: real offline-open dialog captures access mode, old GET counts and migrated-path provenance; edited data accurately labeled")
owner.perform=function()return cache end
owner:search(new,{title="Synthetic"})
eq(UI.last.ok_text,"Connetti");eq(onlineCalls,0)
UI.last.ok_callback();eq(onlineCalls,1);diag=diagnosticButton();has(diag,"Ricerca online avviata");lacks(diag,"nessuna nuova richiesta Internet")
owner.perform=function()error("synthetic online failure")end
owner:search(new,{title="Synthetic"});UI.last.ok_callback();eq(onlineCalls,2)
diag=diagnosticButton();has(diag,"Ricerca online non riuscita");lacks(diag,"nessuna nuova richiesta Internet")
owner:show(new,cache,nil,"shared");diag=diagnosticButton();has(diag,"Cache locale condivisa della serie");lacks(diag,"Cache migrata:")
owner:show(new,cache);diag=diagnosticButton();has(diag,"Modalità di apertura non registrata")
print("PASS: online success, failed online fallback, shared-series cache and unspecified calls never falsely claim an offline per-file opening")
local menu={};owner:addToMainMenu(menu)
local found
for _,item in ipairs(menu.bookinfoit.sub_item_table) do
    if item.text=="Migra cache / cambio cartella" then
        for _,action in ipairs(item.sub_item_table) do
            if action.text=="Dettaglio ultima migrazione" then found=true;action.callback() end
        end
    end
end
assert(found);has(UI.last.text,"Registro Beta.8");has(UI.last.text,rel);eq(writes,4);eq(onlineCalls,2)
-- Recover the Beta.8 journal after a report: unchanged undo conditions still apply.
owner.entries[new]=cache
local undo=assert(M.undoPlan(owner));eq(#undo.ready,1);assert(M.undo(owner,undo,save));eq(owner.entries[new],nil);eq(owner.entries[old],cache)
eq(M.origin(owner,new,cache),nil)
print("PASS: actual report-menu action is read-only and old journal remains reversible after viewing; original data retained")
