-- SPDX-License-Identifier: GPL-3.0-only
-- Local, explicit transfer of BookInfo IT associations on Kindle.
-- The old associations are retained: only absent destination keys are added.
-- A persistent, checked journal makes the last transfer reversible (including
-- an interrupted transfer), without deleting edited/newer destination results.
local M={}
local keys={"entries","manual_queries","automatic_queries"}
local ROOT="/mnt/us/"
local excluded={koreader=true,system=true,settings=true,plugins=true,patches=true,cache=true,fonts=true,backups=true,docsettings=true,resources=true}
local function shallow(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end
local function clone(v,seen)
    if type(v)~="table" then return v end
    seen=seen or {}
    if seen[v] then return seen[v] end
    local out={};seen[v]=out
    for k,x in pairs(v) do out[k]=clone(x,seen) end
    return out
end
local function equal(a,b,seen)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    seen=seen or {}
    if seen[a] and seen[a][b] then return true end
    seen[a]=seen[a] or {};seen[a][b]=true
    for k,v in pairs(a) do if not equal(v,b[k],seen) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
M.equal=equal

-- Keep paths lexical and exact. No path traversal, hidden/system components,
-- repeated separators, relative paths or source/target overlap.
local function path(s,root)
    if type(s)~="string" or s:find("[%z\1-\31\127]") or s:find("\\",1,true) then return nil end
    if root then s=s:gsub("/+$","") end
    if s:sub(1,#ROOT)~=ROOT or #s<=#ROOT or s:find("//",1,true) or s:sub(-1)=="/" then return nil end
    for part in s:sub(#ROOT+1):gmatch("[^/]+") do
        if part:sub(1,1)=="." or excluded[part:lower()] or part:lower():match("%.sdr$") then return nil end
    end
    return s
end
local function under(s,root)
    return type(s)=="string" and s:sub(1,#root+1)==root.."/"
end
local function roots(src,dst)
    src,dst=path(src,true),path(dst,true)
    if not src or not dst then return nil,"Usa due cartelle della memoria Kindle (/mnt/us/...), non cartelle di sistema." end
    local a,b=src:lower(),dst:lower()
    if a==b or under(a,b) or under(b,a) then return nil,"Le cartelle devono essere diverse e non contenute l'una nell'altra." end
    return src,dst
end
local function mode(fs,p)
    local ok,v,_,code=pcall(fs.symlinkattributes,p,"mode")
    if not ok then return "error" end
    if type(v)=="string" then return v end
    if code==2 then return "missing" end
    return "error"
end
-- Walk every component below the known Kindle storage root. Refuse symlinks,
-- unreadable ancestors and non-directory intermediates. Missing is distinct
-- from permissions/I/O errors; it is not guessed from a nil return value.
local function kind(fs,p)
    if not path(p,false) then return "error" end
    local cur="/mnt/us"
    for component in p:sub(#ROOT+1):gmatch("[^/]+") do
        cur=cur.."/"..component
        local m=mode(fs,cur)
        if m=="missing" then return "missing" end
        if m=="error" or m=="link" then return "error" end
        if cur==p then return m end
        if m~="directory" then return "error" end
    end
    return "error"
end
local function valid(k,v)
    return k=="automatic_queries" and v==true or k~="automatic_queries" and type(v)=="table"
end
local function values(maps,p)
    local v={}
    for _,k in ipairs(keys) do
        if maps[k][p]~=nil then v[k]=maps[k][p] end
    end
    return v
end
local function mapTypes(maps)
    for _,k in ipairs(keys) do if type(maps[k])~="table" then return false end end
    return true
end
local function empty(v) return next(v)==nil end
function M.plan(maps,src,dst,fs)
    if not mapTypes(maps) then return nil,"La cache o le preferenze non hanno il formato previsto." end
    local s,d=roots(src,dst)
    if not s then return nil,d end
    local sm=kind(fs,s)
    if sm~="directory" and sm~="missing" then return nil,"Cartella di origine non leggibile o non sicura." end
    if kind(fs,d)~="directory" then return nil,"Crea prima la cartella di destinazione sul Kindle." end
    local all,occupied,counts={},{},{}
    for _,k in ipairs(keys) do
        for p in pairs(maps[k]) do
            if type(p)=="string" then
                local low=p:lower()
                if occupied[low] and occupied[low]~=p then occupied[low]=false
                elseif occupied[low]==nil then occupied[low]=p end
                if under(p,s) and not all[p] then
                    all[p]=true
                    local target=(d..p:sub(#s+1)):lower()
                    counts[target]=(counts[target] or 0)+1
                end
            end
        end
    end
    local list={}
    for p in pairs(all) do list[#list+1]=p end
    table.sort(list)
    local out={source=s,target=d,items={},found=#list,ready=0,already=0,conflict=0,missing=0,source_present=0,unsafe=0,cached=0,preferences=0}
    for _,p in ipairs(list) do
        local new=d..p:sub(#s+1)
        local oldv,newv=values(maps,p),values(maps,new)
        local safe=path(p,false) and path(new,false)
        for k,v in pairs(oldv) do if not valid(k,v) then safe=false end end
        local lower=new:lower()
        if not safe then out.unsafe=out.unsafe+1
        elseif counts[lower]>1 or (occupied[lower]~=nil and occupied[lower]~=new) then out.conflict=out.conflict+1
        else
            local destKind,sourceKind=kind(fs,new),kind(fs,p)
            if destKind=="error" or sourceKind=="error" then out.unsafe=out.unsafe+1
            elseif destKind=="missing" then out.missing=out.missing+1
            elseif destKind~="file" then out.unsafe=out.unsafe+1
            elseif not empty(newv) then
                if equal(oldv,newv) then out.already=out.already+1 else out.conflict=out.conflict+1 end
            elseif sourceKind~="missing" then
                -- If also copied rather than moved, the files may differ.
                -- Do not hash large comic archives or guess their identity.
                out.source_present=out.source_present+1
            else
                out.ready=out.ready+1
                if oldv.entries then out.cached=out.cached+1 end
                if oldv.manual_queries or oldv.automatic_queries then out.preferences=out.preferences+1 end
                out.items[#out.items+1]={from=p,to=new,values=clone(oldv)}
            end
        end
    end
    return out
end

function M.maps(owner)
    if type(owner.entries)~="table" or type(owner.cache.data)~="table" or type(owner.options.data)~="table" then return nil,"Impostazioni non disponibili." end
    local out={entries=owner.entries}
    for _,k in ipairs({"manual_queries","automatic_queries"}) do
        local v=owner.options.data[k]
        if v~=nil and type(v)~="table" then return nil,"Preferenze non valide." end
        out[k]=v or {}
    end
    return out
end

-- LuaSettings:flush() does not reliably propagate I/O failures. Serialize a
-- sibling staging file, read it back through LuaSettings, then rename it over
-- the live settings only after checking all fields. The rename is same-FS.
-- Never remove the live settings file, never touch a book.
function M.atomicReplace(settings,data,factory,fs,ops)
    ops=ops or {}
    local rename,remove=ops.rename or os.rename,ops.remove or os.remove
    local file=settings.file
    if type(file)~="string" or type(data)~="table" then error("Impostazioni senza percorso") end
    local m=mode(fs,file)
    if m~="file" and m~="missing" then error("File delle impostazioni non sicuro") end
    local tmp
    for i=1,100 do
        local candidate=file..".biit-migrate-"..tostring(os.time()).."-"..i
        if mode(fs,candidate)=="missing" and mode(fs,candidate..".old")=="missing" then tmp=candidate;break end
    end
    if not tmp then error("Impossibile creare file temporaneo") end
    local ok,err=pcall(function()
        local staging=factory:wrap(data);staging.file=tmp
        local result=staging:flush()
        if result==false or mode(fs,tmp)~="file" then error("Scrittura temporanea non riuscita") end
        local check=factory:open(tmp)
        if not equal(check.data,data) then error("Verifica del file temporaneo non riuscita") end
        if not rename(tmp,file) then error("Sostituzione delle impostazioni non riuscita") end
        -- On successful rename, the staged verified bytes are the live file.
        settings.data=data
    end)
    if not ok then
        -- Only an exclusively chosen staging filename; no book/cache deleted.
        if mode(fs,tmp)=="file" then pcall(remove,tmp) end
        error(err)
    end
end

local function readJournal(owner)
    if type(owner.migration.data)~="table" then return nil,"Registro di migrazione non leggibile." end
    local j=owner.migration.data.last
    if j==nil then return false end
    if type(j)~="table" or j.version~=1 or (j.phase~="pending" and j.phase~="complete" and j.phase~="undone") or type(j.items)~="table" then return nil,"Registro di migrazione non valido." end
    local s,d=roots(j.source,j.target)
    if not s or s~=j.source or d~=j.target then return nil,"Registro di migrazione non valido." end
    local seen={}
    for _,i in ipairs(j.items) do
        if type(i)~="table" or not path(i.from,false) or not path(i.to,false) or not under(i.from,s)
            or i.to~=d..i.from:sub(#s+1) or seen[i.to:lower()] or type(i.values)~="table" or empty(i.values) then return nil,"Registro di migrazione non valido." end
        seen[i.to:lower()]=true
        for k,v in pairs(i.values) do
            if (k~="entries" and k~="manual_queries" and k~="automatic_queries") or not valid(k,v) then return nil,"Registro di migrazione non valido." end
        end
    end
    return j
end
M.journal=readJournal

local function writeJournal(owner,j,save)
    local data=shallow(owner.migration.data)
    data.last=clone(j)
    save(owner.migration,data)
end
local function copyMaps(maps)
    local out={}
    for _,k in ipairs(keys) do out[k]=shallow(maps[k]) end
    return out
end
local function writeMaps(owner,old,new,save)
    local options=shallow(owner.options.data)
    local changed=false
    for _,k in ipairs({"manual_queries","automatic_queries"}) do
        if not equal(old[k],new[k]) then options[k]=new[k];changed=true end
    end
    if changed then save(owner.options,options) end
    if not equal(old.entries,new.entries) then
        local data=shallow(owner.cache.data);data.entries=new.entries
        save(owner.cache,data)
        owner.entries=owner.cache.data.entries
    end
end

-- The preview is never written. Rebuild and compare it immediately before
-- confirmation takes effect. Journal is durable before either live write.
-- A partial write leaves phase=pending; undo can safely recover it.
function M.apply(owner,preview,fs,save)
    local prev,why=readJournal(owner)
    if why then return nil,why end
    if prev and prev.phase=="pending" then return nil,"Completa prima il ripristino della migrazione interrotta." end
    local old,err=M.maps(owner)
    if not old then return nil,err end
    local fresh,err2=M.plan(old,preview.source,preview.target,fs)
    if not fresh then return nil,err2 end
    if not equal(preview,fresh) then return nil,"I file o la cache sono cambiati. Ripeti l'analisi." end
    if fresh.ready==0 then return nil,"Non ci sono associazioni da migrare." end
    local j={version=1,phase="pending",source=fresh.source,target=fresh.target,at=os.time(),items=clone(fresh.items)}
    local new=copyMaps(old)
    for _,i in ipairs(j.items) do
        for k,v in pairs(i.values) do new[k][i.to]=clone(v) end
    end
    local ok=pcall(function()
        writeJournal(owner,j,save)
        writeMaps(owner,old,new,save)
        j.phase="complete";writeJournal(owner,j,save)
    end)
    if not ok then
        return nil,"Scrittura non completata. Le associazioni originali sono conservate. Usa 'Annulla ultima migrazione' se il registro indica una migrazione interrotta."
    end
    return {copied=fresh.ready,cached=fresh.cached,preferences=fresh.preferences}
end

function M.undoPlan(owner)
    local j,why=readJournal(owner)
    if why then return nil,why end
    if not j or j.phase=="undone" then return nil,"Nessuna migrazione da annullare." end
    local maps,err=M.maps(owner)
    if not maps then return nil,err end
    local out={journal=clone(j),ready={},skip=0,absent=0}
    for _,i in ipairs(j.items) do
        local dst=values(maps,i.to)
        if empty(dst) then out.absent=out.absent+1
        else
            local src=values(maps,i.from)
            local safe=true
            -- All current destination data must belong to this transaction,
            -- AND the identical original must still exist. Missing destination
            -- fields are allowed after a crash/partial undo.
            for k,v in pairs(dst) do
                if i.values[k]==nil or not equal(v,i.values[k]) or not equal(src[k],i.values[k]) then safe=false;break end
            end
            if safe then out.ready[#out.ready+1]=i else out.skip=out.skip+1 end
        end
    end
    return out
end
function M.undo(owner,preview,save)
    local now,err=M.undoPlan(owner)
    if not now then return nil,err end
    if not equal(now,preview) then return nil,"I dati sono cambiati. Ripeti l'analisi del ripristino." end
    local old,why=M.maps(owner)
    if not old then return nil,why end
    local new=copyMaps(old)
    for _,i in ipairs(now.ready) do
        for _,k in ipairs(keys) do if i.values[k]~=nil then new[k][i.to]=nil end end
    end
    local j=clone(now.journal)
    local ok=pcall(function()
        j.phase="pending";writeJournal(owner,j,save)
        writeMaps(owner,old,new,save)
        j.phase="undone";writeJournal(owner,j,save)
    end)
    if not ok then return nil,"Ripristino interrotto. Ripeti 'Annulla ultima migrazione' dopo aver verificato lo spazio libero." end
    return {removed=#now.ready,skipped=now.skip,absent=now.absent}
end
return M
