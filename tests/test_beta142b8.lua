-- SPDX-License-Identifier: GPL-3.0-only
-- Synthetic filesystem and settings. No real device books or online access.
local M=dofile("cache_migration.lua")
local function eq(a,b) assert(M.equal(a,b),tostring(a).." ~= "..tostring(b)) end
local function maps()
    return {entries={},manual_queries={},automatic_queries={}}
end
local s,d="/mnt/us/documents","/mnt/us/libri"
local nodes={["/mnt/us/documents"]="directory",["/mnt/us/libri"]="directory"}
local fs={}
function fs.symlinkattributes(p,field)
    if nodes[p]=="denied" then return nil,"permission denied",13 end
    if not nodes[p] then return nil,"not found",2 end
    return nodes[p]
end
local function add(p,mode)
    local parent=p:match("^(.*)/[^/]+$")
    if parent and parent~="/mnt/us" and parent~="/mnt" and parent~="" and not nodes[parent] then add(parent,"directory") end
    nodes[p]=mode or "file"
end
local function rec(title)
    return {title=title,description="Trama sintetica: "..title,rating=4.5,rating_source="Fonte verificata",at=123,notes={"nota"},anthology_index={"Storia"},anthology_index_credits={{writer="Autore"}}}
end
local a="Fumetti/øNick Raider 003.cbz"
local b="Manga/Serie 01.cbr"
local c="Romanzi/Libro.epub"
local e="PDF/Manuale.pdf"
local m=maps()
m.entries[s.."/"..a]=rec("Nick Raider")
m.manual_queries[s.."/"..a]={title="Nick Raider # 3",anime_url="https://example.invalid/albo",explicit_query=true}
m.entries[s.."/"..b]=rec("Serie")
m.automatic_queries[s.."/"..b]=true
m.manual_queries[s.."/"..c]={title="Romanzo",isbn="1234567890",explicit_query=true}
m.automatic_queries[s.."/"..e]=true
for _,rel in ipairs({a,b,c,e}) do add(d.."/"..rel) end
m.entries[s.."/missing.epub"]=rec("Missing")
m.entries[s.."/present.pdf"]=rec("Still here");add(s.."/present.pdf");add(d.."/present.pdf")
m.entries[s.."/conflict.cbz"]=rec("Old");m.entries[d.."/conflict.cbz"]=rec("New");add(d.."/conflict.cbz")
m.entries[s.."/already.cbz"]=rec("Same");m.entries[d.."/already.cbz"]=rec("Same");add(d.."/already.cbz")
m.entries[s.."/symlink/book.cbz"]=rec("Link");add(d.."/symlink","link")
m.entries[s.."/bad/../book.pdf"]=rec("Traversal")
m.entries[s.."/denied/book.pdf"]=rec("Denied");add(s.."/denied","denied");add(d.."/denied/book.pdf")
m.entries[s.."-other/book.pdf"]=rec("Outside")
m.entries[s.."/CASE.cbz"]=rec("Case");m.entries[s.."/case.cbz"]=rec("Case2");add(d.."/CASE.cbz")
m.entries[s.."/case-conflict.cbz"]=rec("Case conflict");m.entries[d.."/CASE-CONFLICT.CBZ"]=rec("Target");add(d.."/case-conflict.cbz")
local p=assert(M.plan(m,s,d,fs))
eq(p.ready,4);eq(p.cached,2);eq(p.preferences,4);eq(p.found,14)
eq(p.already,1);eq(p.conflict,4);eq(p.missing,1);eq(p.source_present,1);eq(p.unsafe,3)
eq(m.entries[d.."/"..a],nil)
print("PASS: preview maps exact nested filenames (including Unicode), cache, manual-only and automatic-only preferences; no writes")
print("PASS: source-present, absent, conflicting, case-colliding, symlink, traversal and unreadable files skipped; prefix boundary respected")
assert(not M.plan(m,s,s.."/libri",fs));assert(not M.plan(m,s,"/mnt/us/DOCUMENTS/libri",fs))
assert(not M.plan(m,"/mnt/us/koreader",d,fs));assert(not M.plan(m,"documents",d,fs));assert(not M.plan(m,s,"/mnt/us/documents/../libri",fs));assert(not M.plan(m,s,"/mnt/us/does-not-exist",fs))
eq(assert(M.plan(m,s.."/",d.."/",fs)).ready,p.ready)
local renamed=maps();renamed.entries["/mnt/us/old_fumetti/Albo.cbz"]=rec("Moved");add("/mnt/us/libri/Fumetti/Albo.cbz")
eq(assert(M.plan(renamed,"/mnt/us/old_fumetti","/mnt/us/libri/Fumetti",fs)).ready,1)
print("PASS: custom disjoint Kindle roots, missing old directory, no system/overlapping/relative destinations")
local function owner(maps)
    return {entries=maps.entries,cache={data={entries=maps.entries,other="keep"}},options={data={manual_queries=maps.manual_queries,automatic_queries=maps.automatic_queries,hardcover_token="synthetic-secret",last_batch_dir="/old"}},migration={data={}}}
end
local o=owner(m)
local writes={}
local function save(setting,data)
    setting.data=data;writes[#writes+1]=setting
end
local applied=assert(M.apply(o,p,fs,save));eq(applied.copied,4);eq(#writes,4);eq(writes[1],o.migration);eq(writes[4],o.migration)
eq(o.migration.data.last.phase,"complete")
eq(o.entries[d.."/"..a],o.entries[s.."/"..a]);eq(o.options.data.manual_queries[d.."/"..a],o.options.data.manual_queries[s.."/"..a])
assert(o.entries[d.."/"..a]~=o.entries[s.."/"..a]);assert(o.entries[d.."/"..a].anthology_index~=o.entries[s.."/"..a].anthology_index)
eq(o.options.data.hardcover_token,"synthetic-secret");eq(o.cache.data.other,"keep");eq(o.entries[d.."/conflict.cbz"].title,"New")
eq(o.options.data.automatic_queries[d.."/"..b],true);eq(o.options.data.automatic_queries[d.."/"..e],true)
eq(o.options.data.manual_queries[d.."/"..c].title,"Romanzo");eq(o.entries[d.."/"..c],nil)
local repeatPlan=assert(M.plan(assert(M.maps(o)),s,d,fs));eq(repeatPlan.ready,0);eq(repeatPlan.already,5)
assert(not M.apply(o,repeatPlan,fs,save));eq(#writes,4)
print("PASS: confirmed migration copies complete nested cache/preferences to new keys, keeps originals/other settings, no overwrite and idempotent rerun")
-- The user has refreshed one destination and removed another original. Never
-- delete either of those copies, even if other fields still match the journal.
o.entries[d.."/"..a].description="Updated after migration"
o.options.data.manual_queries[s.."/"..c]=nil
local u=assert(M.undoPlan(o));eq(#u.ready,2);eq(u.skip,2)
assert(M.undo(o,u,save))
eq(o.entries[d.."/"..a].description,"Updated after migration")
eq(o.options.data.manual_queries[d.."/"..c].title,"Romanzo")
eq(o.entries[d.."/"..b],nil);eq(o.options.data.automatic_queries[d.."/"..b],nil);eq(o.options.data.automatic_queries[d.."/"..e],nil)
eq(o.entries[s.."/"..b].title,"Serie")
eq(o.migration.data.last.phase,"undone")
assert(not M.undoPlan(o))
print("PASS: persistent undo removes only unchanged copies whose original remains identical; later refresh/manual changes and missing originals preserved")
local t=maps();t.entries[s.."/one.cbz"]=rec("One");t.manual_queries[s.."/one.cbz"]={title="Manual"};add(d.."/one.cbz")
local q=assert(M.plan(t,s,d,fs));local o2=owner(t)
-- Change after preview: no journal or write occurs.
o2.entries[d.."/one.cbz"]=rec("New")
local count=#writes;assert(not M.apply(o2,q,fs,save));eq(#writes,count);o2.entries[d.."/one.cbz"]=nil
-- Simulated full disk after options write but before cache write.
local function faulty(setting,data) if setting==o2.cache then error("disk full") end;save(setting,data) end
assert(not M.apply(o2,q,fs,faulty));eq(o2.migration.data.last.phase,"pending")
eq(o2.entries[d.."/one.cbz"],nil);eq(o2.options.data.manual_queries[d.."/one.cbz"].title,"Manual")
assert(not M.apply(o2,q,fs,save))
-- Reopen settings in a new plugin object. Recovery is durable and idempotent.
local reopened={entries=o2.cache.data.entries,cache=o2.cache,options=o2.options,migration=o2.migration}
local pending=assert(M.undoPlan(reopened));eq(#pending.ready,1)
assert(M.undo(reopened,pending,save));eq(reopened.options.data.manual_queries[d.."/one.cbz"],nil);eq(reopened.entries[s.."/one.cbz"].title,"One")
print("PASS: stale preview aborts before any write; interrupted cross-settings migration can be undone after restart, original cache intact")
local corrupt=owner(t);corrupt.migration.data.last={version=1,phase="pending",source=s,target=d,items={{from=s.."/x",to="/etc/test",values={entries={}}}}}
assert(not M.undoPlan(corrupt));assert(not M.apply(corrupt,q,fs,save))
print("PASS: invalid journal cannot redirect or delete another path")

-- Real filesystem validation of atomic settings replacement, using a small
-- LuaSettings-compatible serializer (not the user's real Kindle settings).
local lfs=require("lfs")
local tmp=os.tmpname();os.remove(tmp);assert(lfs.mkdir(tmp))
local function serialize(v)
    if type(v)=="string" then return string.format("%q",v)
    elseif type(v)=="number" or type(v)=="boolean" then return tostring(v)
    elseif type(v)=="table" then
        local r={"{"};for k,x in pairs(v) do r[#r+1]="["..serialize(k).."]="..serialize(x).."," end;r[#r+1]="}";return table.concat(r)
    else error("unsupported") end
end
local Factory={}
function Factory:wrap(data) return setmetatable({data=data},{__index=self}) end
function Factory:open(file)
    local ok,data=pcall(dofile,file)
    local o=self:wrap(ok and data or {});o.file=file;return o
end
function Factory:readSetting(k,default) local v=self.data[k];if v==nil then return default end;return v end
function Factory:flush()
    local f=assert(io.open(self.file,"wb"));assert(f:write("return "..serialize(self.data)));assert(f:close());return self
end
local settings=Factory:open(tmp.."/cache.lua");settings.data={entries={old=rec("Before")}};settings:flush()
local newdata={entries={old=rec("Before"),new=rec("After")}}
local function failRename()return nil,"simulated rename failure" end
assert(not pcall(M.atomicReplace,settings,newdata,Factory,lfs,{rename=failRename}))
eq(Factory:open(settings.file).data,settings.data);eq(settings.data.entries.new,nil)
local realFlush=Factory.flush
function Factory:flush() local f=assert(io.open(self.file,"wb"));f:write("incomplete");f:close();return self end
assert(not pcall(M.atomicReplace,settings,newdata,Factory,lfs));eq(settings.data.entries.new,nil)
Factory.flush=realFlush
M.atomicReplace(settings,newdata,Factory,lfs);eq(Factory:open(settings.file).data,newdata)
for f in lfs.dir(tmp) do if f~="." and f~=".." then assert(f=="cache.lua");os.remove(tmp.."/"..f) end end
assert(lfs.rmdir(tmp))
print("PASS: actual filesystem staging, checked readback, atomic rename, corrupt staging and failed rename leave live cache intact; temporary files cleaned")

-- Integration with actual BookInfoIT main.lua menu and cached offline open.
-- Kindle paths are simulated; settings writes use real files in a temp dir.
local UI={last=nil,show=function(self,obj)self.last=obj end,close=function()end}
local onlineCalls,searchCalls,shown=0,0,0
local kfile=d.."/Menu/Book.cbz";local ofile=s.."/Menu/Book.cbz";add(kfile)
local dir=os.tmpname();os.remove(dir);assert(lfs.mkdir(dir))
local fakefs={}
function fakefs.symlinkattributes(p,field)
    if p:sub(1,8)=="/mnt/us/" then return fs.symlinkattributes(p,field) end
    return lfs.symlinkattributes(p,field)
end
function fakefs.attributes(p,field)
    if p:sub(1,8)=="/mnt/us/" then return fs.symlinkattributes(p,field) end
    return lfs.attributes(p,field)
end
package.loaded["datastorage"]={getSettingsDir=function()return dir end}
package.loaded["luasettings"]=Factory
package.loaded["libs/libkoreader-lfs"]=fakefs
for _,name in ipairs({"ui/event","docsettings","apps/filemanager/filemanagerbookinfo","logger"}) do package.loaded[name]={} end
for _,name in ipairs({"ui/widget/infomessage","ui/widget/inputdialog","ui/widget/textviewer","ui/widget/confirmbox"}) do package.loaded[name]={new=function(_,t)return t end} end
package.loaded["ui/uimanager"]=UI
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,t)return t end}
package.loaded["ui/network/manager"]={isConnected=function()return false end,runWhenOnline=function()onlineCalls=onlineCalls+1;error("unexpected network") end}
local P=dofile("./main.lua")
local cache=Factory:open(dir.."/bookinfoit_cache.lua");cache.data.entries={[ofile]=rec("Offline")};cache:flush()
local options=Factory:open(dir.."/bookinfoit_options.lua");options.data.manual_queries={[ofile]={title="Offline",explicit_query=true}};options:flush()
local inst=setmetatable({cache=cache,options=options,entries=cache.data.entries,auto_attempted={},search=function()searchCalls=searchCalls+1;error("unexpected online search") end,show=function(_,f,r)eq(f,kfile);eq(r.title,"Offline");shown=shown+1 end},{__index=P})
local menu={};inst:addToMainMenu(menu)
local migration
for _,item in ipairs(menu.bookinfoit.sub_item_table) do if item.text=="Migra cache / cambio cartella" then migration=item end end
assert(migration and #migration.sub_item_table==4)
migration.sub_item_table[1].callback()
assert(UI.last and UI.last.ok_text=="Migra");eq(inst.entries[kfile],nil)
UI.last.ok_callback()
eq(inst.entries[kfile].title,"Offline");eq(Factory:open(cache.file).data.entries[kfile].title,"Offline")
eq(inst:manualQuery(kfile).title,"Offline")
inst:open(kfile);eq(shown,1);eq(onlineCalls,0);eq(searchCalls,0)
-- New KOReader instance loads saved cache and preferences (not just RAM).
local disk=Factory:open(cache.file);local op=Factory:open(options.file)
inst.cache=disk;inst.entries=disk.data.entries;inst.options=op;inst.migration=nil
inst:open(kfile);eq(shown,2);eq(inst:manualQuery(kfile).title,"Offline")
migration.sub_item_table[3].callback();assert(UI.last.ok_text=="Ripristina");UI.last.ok_callback()
eq(inst.entries[kfile],nil);eq(inst.entries[ofile].title,"Offline");eq(inst.options.data.manual_queries[kfile],nil)
eq(onlineCalls,0);eq(searchCalls,0)
for f in lfs.dir(dir) do if f~="." and f~=".." then os.remove(dir.."/"..f) end end;assert(lfs.rmdir(dir))
print("PASS: actual plugin menu/confirmation/undo, persistent settings and reopening migrated records offline after a simulated restart without network")
