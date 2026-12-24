-- SPDX-License-Identifier: GPL-3.0-only
local WidgetContainer=require("ui/widget/container/widgetcontainer")
local UIManager=require("ui/uimanager")
local DataStorage=require("datastorage")
local LuaSettings=require("luasettings")
local InfoMessage=require("ui/widget/infomessage")
local InputDialog=require("ui/widget/inputdialog")
local TextViewer=require("ui/widget/textviewer")
local ConfirmBox=require("ui/widget/confirmbox")
local Event=require("ui/event")
local DocSettings=require("docsettings")
local BookInfo=require("apps/filemanager/filemanagerbookinfo")
local lfs=require("libs/libkoreader-lfs")
local NetworkMgr=require("ui/network/manager")
local logger=require("logger")
local source=debug.getinfo(1,"S").source
local dir=source:match("^@(.*[/\\])") or "plugins/bookinfoit.koplugin/"
local P=dofile(dir.."providers.lua")
local T=dofile(dir.."transport.lua")
local C=dofile(dir.."catalog.lua")
local V=dofile(dir.."presentation.lua")
local HC=dofile(dir.."hardcover_read.lua")
local I=dofile(dir.."identity.lua")
local NV=dofile(dir.."native_view.lua")
local A=dofile(dir.."anilist.lua")
local S=dofile(dir.."series.lua")
local POST=dofile(dir.."public_post.lua")
local W=dofile(dir.."wikidata.lua")
local F=dofile(dir.."folders.lua")
local R=dofile(dir.."request_cache.lua")
local Ant=dofile(dir.."anthology.lua")
local Migration=dofile(dir.."cache_migration.lua")
local BookInfoIT=WidgetContainer:extend{ name="bookinfoit", is_doc_only=false }
local function message(s) UIManager:show(InfoMessage:new{text=s}) end
-- Ask before handing a disconnected device to KOReader's network manager.
-- Reading cached entries, diagnostics and saving metadata never use this gate.
function BookInfoIT:withOnline(action,callback)
    local ok,connected=pcall(function() return NetworkMgr:isConnected() end)
    local function proceed()
        if self._bookinfoit_closed or self.busy then return end
        NetworkMgr:runWhenOnline(callback)
    end
    if ok and connected then proceed();return end
    UIManager:show(ConfirmBox:new{
        text=action.." richiede una connessione Internet. Vuoi attivare il Wi-Fi? I dati salvati restano invariati se annulli.",
        ok_text="Connetti",cancel_text="Annulla",ok_callback=proceed,
    })
end
local function file_ok(f) return type(f)=="string" and lfs.attributes(f,"mode")=="file" end
local function str(s) if type(s)=="table" then local a={}; for _,v in ipairs(s) do if type(v)=="string" then a[#a+1]=v end end; return table.concat(a,", ") end; return type(s)=="string" and P.clean(s) or "" end
local function copy(t) local o={}; if type(t)=="table" then for k,v in pairs(t) do o[k]=v end end; return o end

local function fmt_decimal(v)
    if type(v)~="number" then return nil end
    return string.format("%.1f",v):gsub("%.",",")
end
local function rating_lines(r)
    if not r or not r.rating then return {"Voto con numero di voti non disponibile."} end
    local full=math.floor(r.rating+0.5)
    if full<0 then full=0 elseif full>5 then full=5 end
    local empty=5-full
    if empty<0 then empty=0 end
    local stars=V.safeStars(r.rating)
    local roundup=(r.rating_source or ""):find("Comic Book RoundUp",1,true)
    local label=roundup and (r.count==1 and "recensione" or "recensioni") or (r.count==1 and "valutazione" or "valutazioni")
    local count=(type(r.count)=="number" and r.count>0) and tostring(r.count).." "..label or "Numero valutazioni non disponibile"
    local source=r.rating_source and ("Fonte: "..r.rating_source) or nil
    local meta=count
    if source and source~="" then meta=meta.." · "..source end
    return {stars.."  "..(fmt_decimal(r.rating) or "-").."/5", meta}
end
local function isbn_from(p)
    local s=str(p.isbn or p.identifiers or p.identifier); for v in s:gmatch("[%dXx%-]+") do local n=v:gsub("%-",""):upper(); if #n==10 or #n==13 then return n end end
end
function BookInfoIT:init()
    self._bookinfoit_closed=false
    self.cache=LuaSettings:open(DataStorage:getSettingsDir().."/bookinfoit_cache.lua")
    self.entries=self.cache:readSetting("entries",{})
    if type(self.entries)~="table" then self.entries={} end
    self.options=LuaSettings:open(DataStorage:getSettingsDir().."/bookinfoit_options.lua")
    self.auto_attempted={}
    self.discovery_cache=R.discovery()
    self.failures=LuaSettings:open(DataStorage:getSettingsDir().."/bookinfoit_failures.lua")
    package.loaded["bookinfoit.bridge"]=self
    self:registerBookshelfTokens()
    if self.ui.menu then self.ui.menu:registerToMainMenu(self) end
    self:registerBookAction()
end
-- One builder for the native file dialog and Bookshelf's local-file fallback.
-- Never use a closed plugin instance; its UI may have been replaced while
-- returning from a book (or while the reader is parked under Bookshelf).
function BookInfoIT:buildBookActionRow(file,props)
    if self._bookinfoit_closed or not file_ok(file) or not F.supported(file) then return end
    return {{text="Voto e trama (IT)",callback=function()
        local owner=package.loaded["bookinfoit.bridge"] or self
        if owner._bookinfoit_closed or not owner.ui or not file_ok(file) then return end
        local ui=owner.ui
        if ui.file_chooser and ui.file_chooser.file_dialog then
            local dlg=ui.file_chooser.file_dialog
            if not UIManager.isWidgetShown or UIManager:isWidgetShown(dlg) then UIManager:close(dlg) end
        end
        owner:open(file,owner==self and props or nil)
    end}}
end
function BookInfoIT:registerBookAction()
    local ui=self.ui
    if self._bookinfoit_closed or not ui or not ui.addFileDialogButtons then return end
    -- KOReader registers by ID (idempotent). Some UIs rebuild their registry.
    local registry=ui.file_dialog_added_buttons
    if registry and registry.index and registry.index.bookinfoit then return end
    ui:addFileDialogButtons("bookinfoit",function(file,is_file,props)
        local owner=package.loaded["bookinfoit.bridge"] or self
        if not owner._bookinfoit_closed then return owner:buildBookActionRow(file,props) end
    end)
end
function BookInfoIT:onBookMetadataChanged() self:registerBookAction() end
function BookInfoIT:onResume() self:registerBookAction() end
function BookInfoIT:onShow() self:registerBookAction() end
function BookInfoIT:refreshLibrary()
    self:registerBookAction()
    -- Native metadata event: refresh visible library where supported.
    -- Bookshelf's light text cache is handled separately after an explicit save.
    if UIManager.broadcastEvent then pcall(function() UIManager:broadcastEvent(Event:new("BookMetadataChanged")) end) end
end
-- Bookshelf 6.6.2 / 6.9.0: exact version gate for its internal popup and per-file page
-- invalidation. Read the metadata as text, never execute a second plugin.
local function bookshelfVersion(bs)
    if type(bs)~="table" or type(bs.path)~="string" then return nil end
    local f=io.open(bs.path.."/_meta.lua","rb")
    if not f then return nil end
    local raw=f:read(4096); f:close()
    return raw and raw:match("version%s*=%s*['\"]([^'\"]+)['\"]")
end
local function supportedBookshelfVersion(version)
    return version=="6.6.2" or version=="6.9.0"
end
local function recordValue(record,key)
    if key=="authors" then return record.authors or record.author end
    return record[key]
end
-- Open details from the fresh text of just the books edited by this session.
-- v6.6.2 and v6.9.0 use the incoming book.title/author and description to build the
-- popup, even when its fresh repository lookup supplies a different record.
-- Do not touch the live shelf record, covers, reading status, user ratings,
-- or other plugins' data. The original widget still constructs the UI.
function BookInfoIT:stopBookshelfPopupBridge()
    local state=self.bookshelf_popup_bridge
    if not state then return end
    state.active=false; state.pending={}
    if state.widget._showBookDetail==state.wrapper then
        state.widget._showBookDetail=state.original
    end
    self.bookshelf_popup_bridge=nil
end
function BookInfoIT:queueBookshelfPopup(file,changes,version)
    if not supportedBookshelfVersion(version) then return "non attivato: versione non verificata" end
    local widget=package.loaded["lib/bookshelf_widget"]
    if type(widget)~="table" or type(widget._showBookDetail)~="function" then return "API scheda non disponibile" end
    local state=self.bookshelf_popup_bridge
    if state and (state.version~=version or state.widget~=widget or widget._showBookDetail~=state.wrapper) then
        -- An intervening plugin changed the method: never stack over it.
        self:stopBookshelfPopupBridge()
        return "API scheda modificata da un altro componente"
    end
    if not state then
        local owner=self
        state={active=true,version=version,widget=widget,original=widget._showBookDetail,pending={}}
        state.wrapper=function(w,book,...)
            local fp=type(book)=="table" and book.filepath
            local expected=state.active and fp and state.pending[fp]
            local selected=book
            if expected then
                local ok,result,status=pcall(function()
                    if version=="6.9.0" and type(w._isRemoteRecord)=="function" and w:_isRemoteRecord(book) then
                        return book,"record remoto non modificato"
                    end
                    local repo=package.loaded["lib/bookshelf_book_repository"]
                    if type(repo)~="table" or type(repo.buildBookMeta)~="function" or not file_ok(fp) then return book,"record non disponibile" end
                    -- An explicit later edit elsewhere must take priority.
                    local path=DocSettings:findCustomMetadataFile(fp)
                    local stored=path and DocSettings.openSettingsFile(path):readSetting("custom_props",{}) or {}
                    local fresh=repo.buildBookMeta(fp,{want_cover=false})
                    if type(fresh)~="table" or fresh.filepath~=fp then return book,"record non disponibile" end
                    local out=copy(book); local matched,changed,mismatch=0,false,false
                    for key,value in pairs(expected) do
                        if stored[key]~=value or str(recordValue(fresh,key))~=str(value) then
                            -- Drop the stale intent, never force a previous saved value.
                            expected[key]=nil; mismatch=true
                        else
                            matched=matched+1
                            if key=="title" then
                                if out.title~=fresh.title then changed=true end
                                out.title=fresh.title
                            elseif key=="authors" then
                                if str(out.authors or out.author)~=str(fresh.authors or fresh.author) or out.author~=fresh.author then changed=true end
                                out.authors=type(fresh.authors)=="table" and copy(fresh.authors) or fresh.authors
                                out.author=fresh.author or (type(fresh.authors)=="table" and fresh.authors[1])
                            elseif key=="description" then
                                -- Preserve the effective description/source choice from the
                                -- repository, including any Hardcover alternate text.
                                if version=="6.9.0" and fresh.file_description==nil
                                    and fresh.hardcover_description==nil and fresh.hardcover_description_text==nil
                                    and (out.hardcover_description or out.hardcover_description_text~=nil) then
                                    -- 6.9.0 buildBookMeta normally returns LOCAL text only;
                                    -- the incoming record may already carry enriched alternatives.
                                    -- Preserve the incoming source selection and alternate text.
                                    local local_desc=fresh.description
                                    if out.file_description~=local_desc then changed=true end
                                    out.file_description=local_desc
                                    if not out.hardcover_description then
                                        if out.description~=local_desc then changed=true end
                                        out.description=local_desc
                                    end
                                else
                                    for _,field in ipairs({"description","file_description","hardcover_description_text","hardcover_description"}) do
                                        if out[field]~=fresh[field] then changed=true end
                                        out[field]=fresh[field]
                                    end
                                end
                            end
                        end
                    end
                    if not next(expected) then state.pending[fp]=nil end
                    if mismatch then return changed and out or book,"verifica parziale: dati modificati o altra fonte" end
                    if matched==0 then return book,"nessun campo confermato" end
                    return changed and out or book,changed and "record scheda aggiornato (campi verificati)" or "record scheda gia aggiornato"
                end)
                owner.last_bookshelf_popup=owner.last_bookshelf_popup or {}
                owner.last_bookshelf_popup[fp]=ok and status or "rilettura scheda non disponibile"
                if ok then selected=result end
            end
            -- Preserve all arguments, return values and original error semantics.
            return state.original(w,selected,...)
        end
        widget._showBookDetail=state.wrapper
        self.bookshelf_popup_bridge=state
    end
    local expected=state.pending[file] or {}
    for _,change in ipairs(changes) do expected[change.key]=change.value end
    state.pending[file]=expected
    return "in attesa di riapertura ("..version..")"
end
-- Bookshelf has a second, in-memory snapshot of CoverBrowser text rows.
-- Its generic metadata event invalidates group caches, but not that snapshot.
-- Use only the already-loaded repository and its text-cache functions; do
-- not load another copy, delete BIM rows, forget publication data or covers.
function BookInfoIT:syncBookshelfText(file,changes,native_state)
    self.last_bookshelf_page_sync=self.last_bookshelf_page_sync or {}
    self.last_bookshelf_popup=self.last_bookshelf_popup or {}
    self.last_bookshelf_page_sync[file]=nil
    self.last_bookshelf_popup[file]=nil
    if not (self.ui and self.ui.bookshelf) then return "non attivo" end
    -- Discard the pending intent if a subsequent save cannot be verified.
    if self.bookshelf_popup_bridge and native_state~="verificata" then self.bookshelf_popup_bridge.pending[file]=nil end
    if native_state~="verificata" then return "non tentata: cache nativa non verificata" end
    local repo=package.loaded["lib/bookshelf_book_repository"]
    if type(repo)~="table" or type(repo.invalidateLightMeta)~="function" or type(repo.invalidateBookCache)~="function" or type(repo.buildBookMeta)~="function" then
        return "API non disponibile"
    end
    local version_ok,version=pcall(bookshelfVersion,self.ui.bookshelf)
    if not version_ok then version=nil end
    local ok,state=pcall(function()
        repo.invalidateLightMeta()
        -- Both verified versions' per-file invalidation notifies the live widget's downstream
        -- page/spine caches; its global BookMetadataChanged event does not.
        if supportedBookshelfVersion(version) and type(repo.invalidateProgressCache)=="function" then
            local page_ok=pcall(repo.invalidateProgressCache,file)
            self.last_bookshelf_page_sync[file]=page_ok and "invalidazione mirata richiesta ("..version..")" or "invalidazione non disponibile"
        else
            self.last_bookshelf_page_sync[file]="API/versione non verificata"
        end
        repo.invalidateBookCache("bookinfoit-save-text")
        local record=repo.buildBookMeta(file,{want_cover=false})
        if type(record)~="table" or record.filepath~=file then return "non confermata" end
        for _,change in ipairs(changes) do
            local value=change.key=="authors" and (record.authors or record.author) or record[change.key]
            if str(value)~=str(change.value) then return "non confermata" end
        end
        return "verificata (rilettura del record testuale)"
    end)
    if not ok then
        if self.bookshelf_popup_bridge then self.bookshelf_popup_bridge.pending[file]=nil end
        logger.warn("BookInfo IT: aggiornamento cache testuale Bookshelf non disponibile")
        return "non disponibile"
    end
    if state:match("^verificata") then
        local bridge_ok,bridge_state=pcall(self.queueBookshelfPopup,self,file,changes,version)
        self.last_bookshelf_popup[file]=bridge_ok and bridge_state or "API scheda non disponibile"
    elseif self.bookshelf_popup_bridge then
        self.bookshelf_popup_bridge.pending[file]=nil
    end
    return state
end
function BookInfoIT:registerBookshelfTokens()
    local bs=self.ui and self.ui.bookshelf
    if bs and bs.registerTokens then
        local ok,err=pcall(function() return bs:registerTokens("bookinfoit",self:tokenDefinitions()) end)
        if not ok then logger.warn("BookInfo IT: token registration unavailable") end
    end
end
function BookInfoIT:tokenDefinitions()
    local function cached(book)
        local active=package.loaded["bookinfoit.bridge"]
        local r=active and book and active:getCached(book.filepath or book.file)
        if r and type(r.rating)=="number" then return r end
        if book and type(book.hardcover_rating)=="number" and book.hardcover_rating>0 and book.hardcover_rating<=5 and tonumber(book.hardcover_ratings_count) and tonumber(book.hardcover_ratings_count)>0 then
            return {rating=book.hardcover_rating,count=tonumber(book.hardcover_ratings_count),rating_source="Hardcover (Bookshelf)"}
        end
        return r
    end
    local function field(fn) return function(book) local r=cached(book);return r and type(r.rating)=="number" and fn(r) or "" end end
    local function public(book)
        local r=cached(book);if not r or type(r.rating)~="number" then return "" end
        if book and tonumber(book.hardcover_rating) and tonumber(book.hardcover_rating)>0 and (r.rating_source or ""):find("Hardcover",1,true) and tonumber(book.hardcover_ratings_count)==tonumber(r.count) and math.abs(tonumber(book.hardcover_rating)-r.rating)<0.051 then return "" end
        return V.stars(r.rating,true).." "..V.decimal(r.rating).."/5"..((r.rating_source or "")~="" and " · "..r.rating_source or "")..(r.count and " ("..r.count..")" or "")
    end
    return {
        biit_public={description="BookInfo IT: voto pubblico e fonte",expand=field(function(r) return V.stars(r.rating,true).." "..V.decimal(r.rating).."/5 · "..(r.rating_source or "") end)},
        biit_line={description="BookInfo IT: voto completo senza duplicati (Hardcover attivo)",expand=public},
        biit_rating={description="BookInfo IT: voto pubblico numerico",expand=field(function(r) return V.decimal(r.rating).."/5" end)},
        biit_stars={description="BookInfo IT: stelle pubbliche",expand=field(function(r) return V.stars(r.rating,true) end)},
        biit_count={description="BookInfo IT: numero di votanti",expand=field(function(r) return r.count and tostring(r.count) or "" end)},
        biit_source={description="BookInfo IT: fonte voto",expand=field(function(r) return r.rating_source or "" end)},
    }
end
function BookInfoIT:onCloseWidget()
    self._bookinfoit_closed=true
    self:stopBookshelfPopupBridge()
    if package.loaded["bookinfoit.bridge"]==self then package.loaded["bookinfoit.bridge"]=nil end
    if self.ui and self.ui.removeFileDialogButtons then self.ui:removeFileDialogButtons("bookinfoit") end
end
function BookInfoIT:current()
    local f=self.ui.document and self.ui.document.file or G_reader_settings:readSetting("lastfile")
    if file_ok(f) then return f end
end
function BookInfoIT:props(file,provided)
    local p=copy(provided)
    if self.ui.document and self.ui.document.file==file then p=copy(self.ui.doc_props or p)
    elseif not next(p) then
        local b=BookInfo:new{ui=self.ui}; local ok,v=pcall(b.getDocProps,b,file)
        if ok and type(v)=="table" then p=copy(v) end
    end
    local cm=DocSettings:findCustomMetadataFile(file)
    if cm then
        local s=DocSettings.openSettingsFile(cm); for k,v in pairs(s:readSetting("custom_props",{}) or {}) do p[k]=v end
    end
    return p
end
function BookInfoIT:book(file,props)
    local p=self:props(file,props); local title=str(p.title)
    if title=="" then title=(file:match("([^/]+)$") or file):gsub("%.[^%.]+$",""):gsub("_"," ") end
    local xml=I.read(file,P);local author=str(p.authors or p.author)
    local identity_note
    title,author,identity_note=I.normalize(file,title,author,xml,P)
    if author=="" and xml.writer then author=xml.writer end
    local isbn=isbn_from(p) or isbn_from({isbn=xml.isbn})
    local url=P.animeURL(xml.web) or P.comicsURL(xml.web)
    return {title=title,author=author,isbn=isbn,manga=P.isManga(file),comic=P.isComic(file),american=P.isAmericanComic(file),anime_url=url,identity_note=identity_note,identity_checked=true},p
end
function BookInfoIT:getCached(file) return file and self.entries[file] end
function BookInfoIT:store(file,r)
    local old=self.entries[file]; self.entries[file]=r
    local ok,err=pcall(function() self.cache:saveSetting("entries",self.entries); self.cache:flush() end)
    if not ok then self.entries[file]=old;error(err) end
end
function BookInfoIT:saveDescription(file,r,refresh,save_identity,identity_only)
    if not file_ok(file) or (not identity_only and (not r.description or r.description=="")) then message("Trama non disponibile."); return end
    if identity_only and not save_identity then return end
    local ok,err=pcall(function()
        local p=self:props(file)
        local s=DocSettings.openSettingsFile(DocSettings:findCustomMetadataFile(file))
        local original=s:readSetting("doc_props")
        if type(original)~="table" then original=copy(p); original.display_title=nil end
        local custom=copy(s:readSetting("custom_props",{}))
        local changes={}
        if not identity_only then changes[#changes+1]={key="description",value=r.description} end
        if save_identity then
            assert(type(r.display_title)=="string" and r.display_title~="","titolo verificato assente")
            changes[#changes+1]={key="title",value=r.display_title}
            if type(r.author)=="string" and r.author~="" then changes[#changes+1]={key="authors",value=r.author} end
        end
        for _,change in ipairs(changes) do
            change.old=custom[change.key] or p[change.key]
            custom[change.key]=change.value
        end
        s:saveSetting("doc_props",original); s:saveSetting("custom_props",custom)
        assert(s:flushCustomMetadata(file),"scrittura non riuscita")
        local path=assert(DocSettings:findCustomMetadataFile(file),"metadati non trovati dopo il salvataggio")
        local persisted=DocSettings.openSettingsFile(path):readSetting("custom_props",{})
        for _,change in ipairs(changes) do
            assert(persisted[change.key]==change.value,"verifica su disco non riuscita: "..change.key)
            p[change.key]=change.value
        end
        p.display_title=p.title or p.display_title
        if self.ui.document and self.ui.document.file==file then
            if self.ui.doc_props then
                for _,change in ipairs(changes) do self.ui.doc_props[change.key]=change.value end
                self.ui.doc_props.display_title=p.display_title
            end
            if self.ui.doc_settings then self.ui.doc_settings:getCustomMetadataFile(true) end
        end
        -- Native cache text only; never delete the record or cover BLOB.
        local cache_ok,cache_state=pcall(function()
            local bm=require("bookinfomanager")
            assert(bm.getBookInfo and bm.setBookInfoProperties,"API cache non disponibile")
            local existing=bm:getBookInfo(file)
            if type(existing)~="table" or existing._no_provider or existing._is_directory then return "non disponibile" end
            if existing.in_progress and tonumber(existing.in_progress)~=0 then return "in elaborazione" end
            if existing.ignore_meta then return "metadati ignorati nelle impostazioni" end
            local delta={};for _,change in ipairs(changes) do delta[change.key]=change.value end
            if not existing.has_meta then
                -- CBZ without embedded text: prime only missing fields already present
                -- in user/local props. No title/author override in metadata sidecar.
                if not delta.title and not existing.title then delta.title=p.title or p.display_title or (file:match("([^/]+)$") or file):gsub("%.[^%.]+$","") end
                if not delta.authors and not existing.authors and type(p.authors)=="string" and p.authors~="" then delta.authors=p.authors end
            end
            bm:setBookInfoProperties(file,delta)
            if not existing.has_meta then bm:setBookInfoProperties(file,{has_meta="Y"}) end
            local check=bm:getBookInfo(file)
            if type(check)~="table" or not check.has_meta then return "non confermata" end
            for _,change in ipairs(changes) do if check[change.key]~=change.value then return "non confermata" end end
            return "verificata"
        end)
        if not cache_ok then logger.warn("BookInfo IT: refresh cache nativa non disponibile; metadati salvati");cache_state="non disponibile" end
        self.last_native_sync=self.last_native_sync or {}
        self.last_native_sync[file]=cache_state
        self.last_bookshelf_sync=self.last_bookshelf_sync or {}
        self.last_bookshelf_sync[file]=self:syncBookshelfText(file,changes,cache_state)
        local chooser=self.ui and self.ui.file_chooser
        if chooser and chooser.resetBookInfoCache then pcall(chooser.resetBookInfoCache,file) end
        self:refreshLibrary()
    end)
    if ok then
        if refresh then pcall(refresh) end
        local notice=""
        local native=self.last_native_sync and self.last_native_sync[file]
        local bookshelf=self.last_bookshelf_sync and self.last_bookshelf_sync[file]
        if native and native~="verificata" then notice=notice.."\nCache nativa: "..native.."." end
        if bookshelf and bookshelf~="non attivo" and not bookshelf:match("^verificata") then
            notice=notice.."\nCache Bookshelf: "..bookshelf..". Se la scheda è vecchia, usa Ricarica metadati."
        elseif native and native~="verificata" then
            notice=notice.."\nSe la scheda è vecchia, usa Ricarica metadati in Bookshelf."
        end
        message((identity_only and "Titolo/autore salvati" or save_identity and "Trama e dati selezionati salvati" or "Trama salvata").." nei metadati personalizzati di KOReader. Il file originale non è stato modificato."..notice)
    else logger.warn("BookInfo IT save:",err); message("Salvataggio non verificato: "..tostring(err).."\nControlla crash.log.") end
end
function BookInfoIT:diagnostics(r,file,access)
    -- The access mode belongs to this particular window, not the persisted
    -- source notes. Old GET statistics are not requests made on reopening.
    local access_labels={
        cache="Cache locale — nessuna nuova richiesta Internet per questa apertura.",
        shared="Cache locale condivisa della serie — nessuna nuova richiesta Internet per questa apertura.",
        online="Ricerca online avviata per questa apertura; vedi esito fonti.",
        fallback="Ricerca online non riuscita; visualizzata la cache precedente.",
    }
    local lines={access_labels[access] or "Modalità di apertura non registrata."}
    if file then
        lines[#lines+1]="File attuale: "..file
        if access=="cache" then
            local ok,from,to,unchanged=pcall(function()
                if not self:loadMigrationStore() then return end
                return Migration.origin(self,file,r)
            end)
            if ok and from then
                lines[#lines+1]=unchanged and "Cache migrata: copia identica al registro dell'ultima migrazione." or "Associazione migrata in precedenza; la scheda attuale è diversa dal registro."
                lines[#lines+1]="Percorso originale: "..from
                lines[#lines+1]="Percorso nuovo: "..to
            end
        end
    end
    lines[#lines+1]=""
    local identity={"Titolo ricerca: "..(r.title or ""),"Autore: "..(r.author or ""),"Fonte autore: "..(r.author_source or "metadati/ricerca"),"Voto: "..(r.rating_source or "non disponibile"),r.rating_url or "", "Trama: "..(r.description_source or "non disponibile"),r.description_url or "", r.excerpt_url and r.excerpt_url~="" and "Estratto: "..r.excerpt_url or ""}
    for _,line in ipairs(identity) do lines[#lines+1]=line end
    if r.comic_identity_url then lines[#lines+1]="Identità albo: ComicsBox (scheda verificata)";lines[#lines+1]=r.comic_identity_url end
    if r.comic_identity_url and type(r.comic_edition)=="table" then
        local e=r.comic_edition
        if e.publisher then lines[#lines+1]="Editore (ComicsBox): "..e.publisher end
        if e.date then lines[#lines+1]="Data editoriale (ComicsBox): "..e.date end
        lines[#lines+1]="Dati editoriali in sola lettura."
    end
    if r.anthology then
        if V.anthologyVerified(r) then
            local e=r.anthology_edition
            lines[#lines+1]="Identità antologia: "..r.anthology_source.." (numero e data verificati)"
            lines[#lines+1]=r.anthology_identity_url
            if e.publisher then lines[#lines+1]="Editore ("..r.anthology_source.."): "..e.publisher end
            lines[#lines+1]="Data editoriale: "..e.date
            if e.pages then lines[#lines+1]="Pagine (catalogo): "..e.pages end
            lines[#lines+1]="Dati editoriali in sola lettura."
        end
        local indexSource=V.anthologyIndexSource(r)
        lines[#lines+1]=indexSource and ("Indice: "..indexSource.." ("..#r.anthology_index.." titoli riconosciuti) · "..r.anthology_index_url) or "Indice: non disponibile o non verificato."
    end
    if r.explicit_query then lines[#lines+1]="Ricerca manuale (titolo/URL conservati separatamente)." end
    if file and self.last_bookshelf_action and self.last_bookshelf_action[file] then
        lines[#lines+1]="Azione Bookshelf: "..self.last_bookshelf_action[file].."."
    end
    if file and self.last_native_sync and self.last_native_sync[file] then lines[#lines+1]="Ultima sincronizzazione cache nativa: "..self.last_native_sync[file].."." end
    if file and self.last_bookshelf_sync and self.last_bookshelf_sync[file] then lines[#lines+1]="Ultima sincronizzazione cache Bookshelf: "..self.last_bookshelf_sync[file].."." end
    if file and self.last_bookshelf_page_sync and self.last_bookshelf_page_sync[file] then lines[#lines+1]="Cache pagine Bookshelf: "..self.last_bookshelf_page_sync[file].."." end
    if file and self.last_bookshelf_popup and self.last_bookshelf_popup[file] then lines[#lines+1]="Scheda Bookshelf: "..self.last_bookshelf_popup[file].."." end
    if file and r.description then
        local ok,state=pcall(function()
            local path=DocSettings:findCustomMetadataFile(file)
            if not path then return "non salvata" end
            local c=DocSettings.openSettingsFile(path):readSetting("custom_props",{})
            if c.description==r.description then return "salvata (verificata nel file metadati)" end
            return c.description and "descrizione diversa" or "non salvata"
        end)
        lines[#lines+1]="Trama nei metadati KOReader: "..(ok and state or "verifica non disponibile").."."
    end

    if r.online_only then lines[#lines+1]="AniList: consultazione online; voto/autore non salvati automaticamente." end
    if type(r.get_stats)=="table" then
        local m=r.get_stats
        local requests,hits=tonumber(m.requests) or 0,tonumber(m.hits) or 0
        lines[#lines+1]=string.format("Statistiche ricerca registrata (non dell’apertura in cache): %d %s GET, %d %s; durata complessiva %d s (risoluzione: secondi interi; POST non conteggiate).",requests,requests==1 and "richiesta" or "richieste",hits,hits==1 and "riutilizzo temporaneo" or "riutilizzi temporanei",tonumber(m.seconds) or 0)
    end
    if r.at then lines[#lines+1]="Data scheda/ricerca salvata: "..os.date("%d/%m/%Y %H:%M",r.at) end
    if r.last_attempt_at then lines[#lines+1]="Ultimo tentativo: "..os.date("%d/%m/%Y %H:%M",r.last_attempt_at) end
    if r.notes and #r.notes>0 then lines[#lines+1]="\nEsito fonti:\n"..table.concat(r.notes,"\n") end
    local visible={};for _,line in ipairs(lines) do if line~="" then visible[#visible+1]=line end end
    UIManager:show(TextViewer:new{title="BookInfo IT · Fonti e diagnostica",text=table.concat(visible,"\n")})
end
function BookInfoIT:queryPreference(file)
    local all=self.options and self.options:readSetting("manual_queries",{}) or {}
    if type(all)=="table" and type(all[file])=="table" then return all[file] end
    local automatic=self.options and self.options:readSetting("automatic_queries",{}) or {}
    if type(automatic)=="table" and automatic[file]==true then return {automatic=true} end
end
function BookInfoIT:manualQuery(file)
    local q=self:queryPreference(file)
    if q and not q.automatic then return copy(q) end
end
function BookInfoIT:queryFrom(file,r)
    local q=self:queryPreference(file)
    if q then return q.automatic and self:book(file) or copy(q) end
    return {title=r.title,author=r.query_author or r.author,isbn=r.isbn,explicit_query=r.explicit_query,manga=P.isManga(file),comic=P.isComic(file),american=P.isAmericanComic(file),anime_url=r.anime_url,manual_rating_url=r.manual_rating_url}
end
function BookInfoIT:show(file,r,refresh,access)
    self:registerBookshelfTokens()
    self:registerBookAction()
    local lines={r.display_title or r.title or "Libro",r.author or "",""}
    for _,line in ipairs(rating_lines(r)) do lines[#lines+1]=line end
    local editorial=V.editorial(r)
    if editorial then lines[#lines+1]="\n"..editorial end
    lines[#lines+1]="\n"..V.content(r)
    if r.description then lines[#lines+1]="\nFonte trama: "..(r.description_source or "") end
    if r.excerpt then lines[#lines+1]="\nESTRATTO EDITORIALE (non trama verificata)\n"..r.excerpt end
    local dlg
    local function close() UIManager:close(dlg); if UIManager.nextTick then UIManager:nextTick(function() self:refreshLibrary() end) end end
    local manual_identity=r.explicit_query and type(r.title)=="string" and r.title~=""
    local eligible_identity=not r.online_only and (manual_identity or r.display_title~=nil or (type(r.author)=="string" and r.author~="" and r.author_source~=nil))
    local function identityNotice()
        if manual_identity then return "\nTitolo/dati inseriti nella ricerca manuale: verifica prima di salvare." end
        if r.author_source=="Ricerca manuale (altro volume)" or r.author_source=="Ricerca manuale (utente)" then return "\nAutore dalla ricerca manuale di un altro volume: verifica prima di salvare." end
        return ""
    end
    local buttons={
        {{text="Salva trama nei metadati",enabled=r.description~=nil,callback=function()
            UIManager:show(ConfirmBox:new{text="Salvare la trama selezionata? Sostituirà l'eventuale descrizione personalizzata esistente, senza modificare il libro.",ok_text="Salva",ok_callback=function() self:saveDescription(file,r,refresh) end})
        end}},
        {{text="Salva trama e titolo/autore",enabled=eligible_identity and r.description~=nil,callback=function()
            local updated=copy(r);local original=self:book(file);updated.display_title=updated.display_title or (r.explicit_query and r.title) or original.title
            UIManager:show(ConfirmBox:new{text="Salvare la trama e i dati: "..(updated.display_title or "").." / "..(updated.author or "").."? Il file originale resta invariato."..identityNotice(),ok_text="Salva",ok_callback=function() self:saveDescription(file,updated,refresh,true) end})
        end}},
        {{text="Salva solo titolo/autore",enabled=eligible_identity,callback=function()
            local updated=copy(r);updated.display_title=updated.display_title or (r.explicit_query and r.title) or self:book(file).title
            UIManager:show(ConfirmBox:new{text="Salvare solo titolo/autore? "..updated.display_title.." / "..(updated.author or "")..identityNotice(),ok_text="Salva",ok_callback=function() self:saveDescription(file,updated,refresh,true,true) end})
        end}},
        {{text="Aggiorna",callback=function() local q=self:queryFrom(file,r);q.force_refresh=true;self:search(file,q,refresh,close) end},{text="Modifica ricerca",callback=function() close();self:editQuery(file,self:queryFrom(file,r),refresh) end}},
        {{text="Fonti e diagnostica",callback=function() self:diagnostics(r,file,access) end},{text="Verifica Hardcover",callback=function() self:checkHardcover(file,r) end}},
        {{text="Chiudi",callback=close}}
    }
    local title="Voto e trama (IT) · 1.4.2 Beta.10"
    local ok,view=pcall(NV.new,file,r,buttons,self.ui,V,title)
    dlg=ok and view or TextViewer:new{title=title,text=table.concat(lines,"\n"),buttons_table=buttons}
    if not ok then logger.warn("BookInfo IT native view:",view) end
    UIManager:show(dlg)
end
function BookInfoIT:hardcoverToken()
    if self.options:readSetting("hardcover_disabled",false) then return nil end
    local configured=self.options:readSetting("hardcover_token")
    if type(configured)=="string" and configured~="" then return configured end
    -- Read only the local, existing Hardcover app configuration; never change it.
    for _,p in ipairs({dir.."../hardcoverapp.koplugin/hardcover_config.lua", "plugins/hardcoverapp.koplugin/hardcover_config.lua"}) do
        if file_ok(p) then
            -- Literal extraction, not execution of another plugin's config.
            local f=io.open(p,"r");if f then local raw=f:read(65536);f:close();local token=raw and (raw:match("token%s*=%s*'([^']+)'") or raw:match('token%s*=%s*"([^"]+)"'));if token then return token end end
        end
    end
end
function BookInfoIT:checkHardcover(file,r)
    if self.busy then message("Ricerca già in corso.");return end
    local token=self:hardcoverToken()
    if not token then message("Token Hardcover non disponibile. Configuralo in Strumenti > Voto e trama (IT) > Hardcover: configura / disattiva.");return end
    local book=self:queryFrom(file,r);if not book.author or book.author=="" then book.author=r.author end
    self:withOnline("Verifica Hardcover",function()
        if self.busy then return end
        self.busy=true
        local wait=InfoMessage:new{text="Verifica pubblica Hardcover…"};UIManager:show(wait)
        UIManager:scheduleIn(0.2,function()
            local ok,c,e=pcall(function()
                local client=HC.client(token,require("json"),lfs)
                if not client then return nil,"token non valido" end
                return C.hardcover(book,client)
            end)
            self.busy=false;UIManager:close(wait)
            if ok and c then
                local result=(c.title or book.title).."\n"..table.concat(c.authors or {},", ").."\n"..(c.rating and (V.decimal(c.rating).."/5 · "..c.count.." valutazioni") or "Voto pubblico non disponibile").."\n"..(c.url or "").."\n\nVerifica in sola lettura: nessun collegamento o voto personale modificato; cache invariata."
                UIManager:show(TextViewer:new{title="Hardcover · Voto pubblico",text=result})
            else message("Hardcover: "..(ok and tostring(e or "nessuna corrispondenza") or "errore della richiesta")..". Cache invariata.") end
        end)
    end)
end
function BookInfoIT:configureHardcover()
    local dlg
    dlg=InputDialog:new{title="Hardcover · token API",input="",description="Inserisci il token solo qui sul Kindle (non in chat). Vuoto = riusa la configurazione locale di hardcoverapp, se disponibile. Le richieste sono in sola lettura, via TLS; il token manuale è salvato in chiaro nelle impostazioni locali.",buttons={{{text="Annulla",callback=function() UIManager:close(dlg) end},{text="Disattiva",callback=function() self.options:saveSetting("hardcover_disabled",true);self.options:delSetting("hardcover_token");self.options:flush();UIManager:close(dlg) end},{text="Salva",callback=function() local v=dlg:getInputText() or "";self.options:saveSetting("hardcover_token",v);self.options:saveSetting("hardcover_disabled",false);self.options:flush();UIManager:close(dlg) end}}}}
    UIManager:show(dlg);dlg:onShowKeyboard()
end
local function sameQuery(old,book)
    return old and old.title==book.title and (old.query_author or old.author or "")== (book.author or "") and (old.isbn or "")== (book.isbn or "") and old.anime_url==book.anime_url and old.manual_rating_url==book.manual_rating_url
end
function BookInfoIT:perform(file,book)
    book.manga=book.manga or P.isManga(file);book.comic=book.comic or P.isComic(file);book.american=book.american or P.isAmericanComic(file)
    if (book.manga or book.comic) and not book.explicit_query and not book.identity_checked then local t,a,n=I.normalize(file,book.title,book.author,I.read(file,P),P);book.title,book.author=t,a;book.identity_note=book.identity_note or n end
    if book.manga then book.title=I.withLocalVolume(file,book.title,book.title,P) end
    local previous=self.entries[file]
    local reused=S.find(self.entries,file,book,P)
    if reused then self:store(file,reused);if self.failures then local failures=self.failures:readSetting("entries",{});failures[file]=nil;self.failures:saveSetting("entries",failures);self.failures:flush() end;return reused end
    local same=sameQuery(previous,book)
    if same then
        if previous.rating_source=="QLibri" then book.cached_qlibri_url=previous.rating_url end
        book.cached_description_url=previous.description_url;book.cached_rating_url=previous.rating_url
        book.cached_comic_identity_url=previous.comic_identity_url
    end
    book.direct_search=true
    book.native_rating_search=true
    book.skip_google=self.google_limited_at and os.time()-self.google_limited_at<900 or false
    book.skip_ddg=self.ddg_limited_at and os.time()-self.ddg_limited_at<300 or false
    book.ddg_limited_reason=book.skip_ddg and self.ddg_limited_reason or nil
    local j=require("json")
    self.discovery_cache=self.discovery_cache or R.discovery()
    local rawfetch,stats=R.wrap(T.new(),self.discovery_cache,book.force_refresh)
    local function fetch(u)
        local ac=u:match('^https://www%.animeclick%.it/') or u:match('^https://animeclick%.it/')
        local cb=u:match('^https://www%.comicsbox%.it/') or u:match('^https://comicsbox%.it/')
        if cb and self.cb_limited_at and os.time()-self.cb_limited_at<300 then return nil,"ComicsBox: pausa ("..(self.cb_limited_reason or "limite di accesso")..")" end
        if ac and self.ac_limited_at and os.time()-self.ac_limited_at<300 then return nil,"AnimeClick: pausa dopo HTTP 429/403" end
        local rs=(u:match('^https://www%.goodreads%.com/') or u:match('^https://goodreads%.com/')) and 'Goodreads' or (u:match('^https://comicbookroundup%.com/') or u:match('^https://www%.comicbookroundup%.com/')) and 'Comic Book RoundUp'
        self.rating_limited=self.rating_limited or {}
        self.rating_limited_reason=self.rating_limited_reason or {}
        if rs and self.rating_limited[rs] and os.time()-self.rating_limited[rs]<300 then
            return nil,rs..": pausa di 5 minuti ("..(self.rating_limited_reason[rs] or "limite di accesso")..")"
        end
        local anthology_site=u:match("^https://inducks%.org/") and "INDUCKS" or u:match("^https://www%.collezionismofumetti%.com/") and "Collezionismo Fumetti" or u:match("^https://www%.losiarnaldo%.com/") and "Archivio Losi Arnaldo" or u:match("^https://www%.topolino%.it/") and "Topolino (sito ufficiale)"
        self.anthology_limited=self.anthology_limited or {}
        if anthology_site and self.anthology_limited[anthology_site] and os.time()-self.anthology_limited[anthology_site]<300 then
            return nil,anthology_site..": pausa dopo limite di accesso"
        end
        local body,err=rawfetch(u)
        if anthology_site then
            local code=tostring(err):match("^HTTP (%d+)$")
            local challenge=Ant.challenge(body)
            if code=="429" or code=="403" or code=="202" or challenge then
                self.anthology_limited[anthology_site]=os.time()
                return nil,challenge or ("HTTP "..code)
            end
        end
        if cb then
            local code=tostring(err):match("^HTTP (%d+)$")
            if code=="429" or code=="403" or code=="202" then
                self.cb_limited_at,self.cb_limited_reason=os.time(),"HTTP "..code
                return nil,"HTTP "..code
            elseif type(body)=="string" and (body:find("cf-chl-",1,true) or body:find("/cdn-cgi/challenge-platform",1,true)) then
                self.cb_limited_at,self.cb_limited_reason=os.time(),"verifica anti-bot"
                return nil,"ComicsBox: verifica anti-bot"
            end
        end
        if rs and P.ratingBlocked(body,err) then
            self.rating_limited[rs]=os.time()
            local reason=P.ratingLimitReason(body,err)
            self.rating_limited_reason[rs]=reason
            return nil,rs..": "..reason
        end
        if ac and (tostring(err):match('429') or tostring(err):match('403') or (type(body)=='string' and (body:find('cf%-chl%-') or body:find('/cdn%-cgi/challenge%-platform')))) then self.ac_limited_at=os.time();return nil,"AnimeClick: richiesta limitata (429/403 o verifica anti-bot)" end
        return body,err
    end
    self.public_post=self.public_post or POST.client(lfs)
    local is_manga=book.manga and not book.comic and (not book.anime_url or P.animeURL(book.anime_url)) and not book.manual_rating_url
    if is_manga then book.catalog_post=function(u,b)
        if self.ac_limited_at and os.time()-self.ac_limited_at<300 then return nil,"AnimeClick: pausa dopo HTTP 429/403" end
        local raw,err=self.public_post(u,b)
        if tostring(err):match('429') or tostring(err):match('403') then self.ac_limited_at=os.time() end
        return raw,err
    end;book.manga_api_first=true;book.no_manga_ddg=true
        book.wiki_lookup=function(title)
            if self.wiki_limited_at and os.time()-self.wiki_limited_at<300 then return {},"pausa dopo HTTP 429/403" end
            local function wf(u) local raw,err=fetch(u);if tostring(err):match('429') or tostring(err):match('403') then self.wiki_limited_at=os.time() end;return raw,err end
            return W.lookup(title,wf,j.decode,P)
        end
    end
    if previous and previous.author_source=="AnimeClick (staff)" and not book.explicit_query then book.author_from_source=true end
    local r=P.lookup(book,fetch,j.decode)
    if r.ddg_limited_at then self.ddg_limited_at=r.ddg_limited_at;self.ddg_limited_reason=r.ddg_limited_reason end
    local transient
    if is_manga and not (r.rating and r.description and r.author and r.author~="") then
        local ok,c,e=pcall(A.lookup,P.seriesTitle(book.title),book.author or "",self.public_post,j,P)
        if ok and c then
            transient=c
            r.notes[#r.notes+1]="AniList: serie compatibile; consultazione online (non salvata)."
            -- Retry a distinct alternate title, then independently verify the page.
            if not book.anime_url and (not r.description or not r.rating) then
                local tried=0
                for _,alias in ipairs(c.aliases) do
                    if P.key(alias)~=P.key(P.seriesTitle(book.title)) and tried<2 then
                        tried=tried+1
                        local q=copy(book);q.title=alias;q.series_aliases=c.aliases;q.cached_description_url=nil;q.cached_rating_url=nil;q.no_manga_ddg=true
                        local alt=P.lookup(q,fetch,j.decode)
                        for _,n in ipairs(alt.notes or {}) do r.notes[#r.notes+1]=n end
                        if alt.description_source=="AnimeClick (serie)" or alt.rating_source=="AnimeClick (serie)" then
                            for _,k in ipairs({"description","description_source","description_url","rating","count","rating_source","rating_url","author","author_source"}) do if alt[k]~=nil and alt[k]~="" then r[k]=alt[k] end end
                            break
                        end
                    end
                end
            end
        else r.notes[#r.notes+1]="AniList: "..(ok and tostring(e or "nessun risultato") or "errore API") end
        -- Legacy sources remain fallback, after the API; no repeated search-engine calls.
        if not book.anime_url and not (r.description and r.rating and r.author and r.author~="") and not r.description then
            local q=copy(book);q.manga_api_first=false;q.skip_ddg=book.skip_ddg or self.ddg_limited_at and os.time()-self.ddg_limited_at<300;q.direct_search=false;q.skip_google=book.skip_google;q.ddg_limited_reason=self.ddg_limited_reason;q.no_manga_ddg=false
            local legacy=P.lookup(q,fetch,j.decode)
            for _,n in ipairs(legacy.notes or {}) do r.notes[#r.notes+1]=n end
            for _,k in ipairs({"description","description_source","description_url","rating","count","rating_source","rating_url","author","author_source","excerpt","excerpt_source","excerpt_url","google_limited_at"}) do if (r[k]==nil or r[k]=="") and legacy[k]~=nil then r[k]=legacy[k] end end
            if legacy.ddg_limited_at then self.ddg_limited_at=legacy.ddg_limited_at;self.ddg_limited_reason=legacy.ddg_limited_reason end
        end
    end
    r.query_author=book.author or "";r.isbn=book.isbn;r.anime_url=book.anime_url;r.manual_rating_url=book.manual_rating_url;r.explicit_query=book.explicit_query and true or nil
    if r.google_limited_at then self.google_limited_at=r.google_limited_at end
    if r.ddg_limited_at then self.ddg_limited_at=r.ddg_limited_at;self.ddg_limited_reason=r.ddg_limited_reason end
    -- Keep Italian synopsis from 1.2.6. Supplemental catalogs provide only authors and public ratings.
    if same and (not r.author or r.author=="") and previous.author and previous.author~="" then r.author,r.author_source=previous.author,previous.author_source end
    if not r.anthology and not (book.comic and (P.repeatedIssueDates(book.title) or (P.issueDate(book.title) and not r.comic_identity_url and not book.anime_url))) then
    local token=self:hardcoverToken();local client=token and HC.client(token,j,lfs)
    if not token and (not r.rating or not r.author or r.author=="") then r.notes[#r.notes+1]="Hardcover: token non disponibile in BookInfo IT (configura nelle impostazioni del plugin)." end
    local hardcover=client and function(q) return C.hardcover(q,client) end
    do
        local function olfetch(u)
            local now=os.time()
            if self.ol_limited_at and now-self.ol_limited_at<60 then return nil,"pausa dopo HTTP 429/403" end
            -- Whole-second clock: two ticks ensure at least one elapsed second.
            if self.ol_last_request and now-self.ol_last_request<2 then return nil,"pausa prudenziale tra richieste Open Library" end
            self.ol_last_request=now
            local body,err=fetch(u)
            if tostring(err):find("429",1,true) or tostring(err):find("403",1,true) then self.ol_limited_at=os.time() end
            return body,err
        end
        local catalog_book=copy(book);if transient and #transient.authors==1 then catalog_book.author_hint=transient.authors[1] end
        local ok,enriched=pcall(C.enrich,r,catalog_book,olfetch,P,j.decode,hardcover)
        if ok then r=enriched else r.notes[#r.notes+1]="Cataloghi aggiuntivi: errore; risultati originali conservati." end
    end
    end -- supplemental book catalogs are not issue-level anthology sources
    local incomplete=not V.anthologyVerified(r) and (not r.rating or not r.description or not r.author or r.author=="")
    if r.anthology and same and V.anthologyVerified(previous) then
        if not V.anthologyVerified(r) then
            -- All catalogue fields are one verified unit. Never merge dates
            -- or story lists from separate or conflicting editions.
            for _,k in ipairs({"anthology_edition","anthology_source","anthology_identity_url","anthology_index","anthology_index_url","anthology_index_source","anthology_index_credits","display_title"}) do r[k]=type(previous[k])=="table" and copy(previous[k]) or previous[k] end
            r.notes[#r.notes+1]="Dati antologia precedenti conservati (non aggiornati)."
        elseif r.display_title==previous.display_title and r.anthology_edition.date==previous.anthology_edition.date and not V.anthologyIndexSource(r) and V.anthologyIndexSource(previous) then
            if V.anthologyIndexSource(previous)=="INDUCKS" or (previous.anthology_identity_url==r.anthology_identity_url and previous.anthology_source==r.anthology_source) then
                for _,k in ipairs({"anthology_index","anthology_index_url","anthology_index_source","anthology_index_credits"}) do r[k]=type(previous[k])=="table" and copy(previous[k]) or previous[k] end
                r.notes[#r.notes+1]="Indice precedente conservato (non aggiornato)."
            end
        end
    elseif same and not r.anthology and not previous.anthology then
        if not r.rating and previous.rating then r.rating,r.count,r.rating_source,r.rating_url=previous.rating,previous.count,previous.rating_source,previous.rating_url;r.notes[#r.notes+1]="Voto precedente conservato (non aggiornato)." end
        if not r.description and previous.description then r.description,r.description_source,r.description_url=previous.description,previous.description_source,previous.description_url;r.notes[#r.notes+1]="Trama precedente conservata (non aggiornata)." end
        if (not r.author or r.author=="") and previous.author then r.author,r.author_source=previous.author,previous.author_source end
        r.display_title=r.display_title or previous.display_title
        if not r.comic_identity_url then
            r.comic_identity_url=previous.comic_identity_url;r.comic_edition=previous.comic_edition
        elseif r.comic_identity_url==previous.comic_identity_url and not r.comic_edition then
            r.comic_edition=previous.comic_edition
        end
        if not r.excerpt and previous.excerpt then r.excerpt,r.excerpt_source,r.excerpt_url=previous.excerpt,previous.excerpt_source,previous.excerpt_url end
    end
    -- A failed/partial automatic query with a different identity must not erase good data.
    if not same and previous and not book.explicit_query and
        ((previous.description and not r.description) or (previous.rating and not r.rating)
        or (V.anthologyVerified(previous) and not V.anthologyVerified(r))) then
        local attempted=r; transient=nil; r=copy(previous);r.notes=copy(attempted.notes);r.notes[#r.notes+1]="Ricerca incompleta: cache precedente conservata, senza unire identità diverse.";r.last_attempt_at=os.time()
    end
    if book.explicit_query and not r.author_source and r.author and r.author~="" and P.key(r.author)==P.key(book.author or "") then r.author_source="Ricerca manuale (utente)" end
    if book.identity_note then
        local note=book.identity_note
        if r.comic_identity_url or V.anthologyVerified(r) then note=note:gsub("scheda da verificare","scheda verificata") end
        r.notes[#r.notes+1]=note
    end
    r.get_stats=stats()
    local unique,seen={},{};for _,note in ipairs(r.notes or {}) do if not seen[note] then unique[#unique+1]=note;seen[note]=true end end;r.notes=unique
    if r.rating or r.description or r.excerpt or (r.comic_identity_url and r.display_title) or V.anthologyVerified(r) or (not r.anthology and r.author_source and r.author and r.author_source~="Ricerca manuale (utente)") then self:store(file,r)
    elseif book.explicit_query then
        r.notes[#r.notes+1]="Ricerca manuale senza dati persistibili; eventuale cache verificata precedente non modificata."
    end
    if self.failures then
        local failures=self.failures:readSetting("entries",{})
        if incomplete and not V.anthologyVerified(r) then failures[file]={at=os.time(),notes=r.notes,title=r.title} else failures[file]=nil end
        self.failures:saveSetting("entries",failures);self.failures:flush()
    end
    if transient and (not r.rating or not r.author or r.author=="") then
        local view=copy(r);view.online_only=true
        if not view.rating and transient.rating then view.rating=transient.rating;view.count=transient.count;view.rating_source=transient.source;view.rating_url="https://anilist.co/manga/"..transient.id end
        if not view.author or view.author=="" then view.author=table.concat(transient.authors,", ");view.author_source="AniList (online)" end
        return view
    end
    return r
end
function BookInfoIT:search(file,book,refresh,on_start)
    if self.busy then message("Ricerca già in corso.");return end
    if not book or not book.title or book.title=="" then message("Inserisci il titolo del libro.");return end
    self:withOnline("La ricerca online",function()
        if self.busy then return end
        if on_start then on_start() end
        self.busy=true;self.auto_attempted[file]=true
        local wait=InfoMessage:new{text="Ricerca voto e trama in corso…"};UIManager:show(wait)
        UIManager:scheduleIn(0.2,function()
            local ok,r=pcall(self.perform,self,file,book)
            self.busy=false;UIManager:close(wait)
            if not ok then logger.warn("BookInfo IT lookup:",r);local old=self:getCached(file);if old then self:show(file,old,refresh,"fallback") else message("Ricerca non riuscita. Controlla crash.log.") end;return end
            if refresh then pcall(refresh) end
            self:refreshLibrary()
            self:show(file,r,refresh,"online")
        end)
    end)
end
function BookInfoIT:batchFolder(path,mode)
    if self.busy then message("Ricerca già in corso.");return end
    if not F.safe(path) then message("Scegli una cartella della libreria, non di sistema.");return end
    self.options:saveSetting("last_batch_dir",path);self.options:flush()
    local ok,files,capped,unreadable=pcall(F.scan,path,lfs)
    if not ok or (#files==0 and unreadable>0) then message("Cartella non leggibile.");return end
    self:batchFiles(files,capped,unreadable)
end
function BookInfoIT:batchFiles(files,capped,unreadable)
    if self.busy then message("Ricerca già in corso.");return end
    local cached,missing=0,0
    for _,f in ipairs(files) do local r=self:getCached(f);if r then cached=cached+1 end;if not r or (not V.anthologyVerified(r) and (not r.description or not r.rating or not r.author or r.author=="")) then missing=missing+1 end end
    local failures=self.failures and self.failures:readSetting("entries",{}) or {}
    local function launch(which)
        local todo={};for _,f in ipairs(files) do local r=self:getCached(f)
            if which=="all" or (which=="missing" and (not r or (not V.anthologyVerified(r) and (not r.description or not r.rating or not r.author or r.author=="")))) or (which=="rating" and (not r or not r.rating)) or (which=="failed" and failures[f]) then todo[#todo+1]=f end
        end
        if #todo==0 then message("Nessun libro da elaborare. Individuati: "..#files.."; in cache: "..cached);return end
        UIManager:show(ConfirmBox:new{text="Elaborare "..#todo.." libri? La ricerca online può attivare il Wi-Fi. Solo cache, nessuna modifica automatica dei metadati. Pausa ogni 5 libri.",ok_text="Avvia",ok_callback=function() NetworkMgr:runWhenOnline(function() self:runBatch(todo,which=="all") end) end})
    end
    local ButtonDialog=require("ui/widget/buttondialog");local dlg
    local function btn(text,which) return {text=text,callback=function() UIManager:close(dlg);launch(which) end} end
    dlg=ButtonDialog:new{title="Libri individuati: "..#files..(capped and " (limite 100 o profondità massima)" or "")..((unreadable or 0)>0 and " · Cartelle non leggibili: "..unreadable or "").."\nIn cache: "..cached.." · Da completare: "..missing,buttons={{btn("Solo dati mancanti","missing")},{btn("Aggiorna tutti","all")},{btn("Solo senza voto","rating")},{btn("Ripeti ricerche incomplete/fallite","failed")},{{text="Annulla",callback=function() UIManager:close(dlg) end}}}}
    UIManager:show(dlg)
end
function BookInfoIT:runBatch(files,force)
    if self.busy then return end;self.busy=true
    local i,success,partial,failed,blocked=0,0,0,0,0;local stopped=false;local log={};local panel
    local function finish()
        self.busy=false;if panel then UIManager:close(panel);panel=nil end
        self:refreshLibrary()
        UIManager:show(TextViewer:new{title="BookInfo IT · Ricerca multipla",text="Completi: "..success.." · Parziali: "..partial.." · Senza risultati: "..failed.." · Bloccati: "..blocked.."\nRimanenti: "..(#files-i).."\n\n"..table.concat(log,"\n")})
    end
    local function step()
        if stopped or i>=#files then finish();return end
        i=i+1;local f=files[i]
        if panel then UIManager:close(panel) end
        panel=InfoMessage:new{text="Libro "..i.."/"..#files.."\n"..(f:match("[^/]+$") or f).."\n"..math.floor((i-1)/#files*100).."% completato · pausa ogni 5 libri."};UIManager:show(panel)
        UIManager:scheduleIn(0.1,function()
            local ok,r=pcall(function() local old=self:getCached(f);local q=self:manualQuery(f) or old and (old.explicit_query or old.anime_url or old.manual_rating_url) and self:queryFrom(f,old) or self:book(f);q.force_refresh=force;return self:perform(f,q) end)
            local persisted=ok and (not r.online_only and r or self:getCached(f))
            if persisted and persisted.rating and persisted.description and persisted.author and persisted.author~="" then success=success+1
            elseif persisted and (persisted.rating or persisted.description or V.anthologyVerified(persisted) or (persisted.author_source and persisted.author)) then partial=partial+1
            elseif ok and (function() local n=table.concat(r.notes or {}," "):lower();return n:find("HTTP 202",1,true) or n:find("429",1,true) or n:find("403",1,true) or n:find("anti-bot",1,true) or n:find("modulo pubblico del catalogo non riconosciuto",1,true) or n:find("tls",1,true) end)() then blocked=blocked+1
            else failed=failed+1 end
            log[#log+1]=(f:match("[^/]+$") or f)..": "..(ok and r.description and "trama" or ok and V.anthologyVerified(r) and "antologia verificata" or "—")..(ok and r.rating and (" / "..V.decimal(r.rating).."/5") or "")..(ok and r.author and r.author~="" and (" / "..r.author) or "")
            if ok and r.online_only then log[#log+1]="AniList: dati online non salvati; ripetere ricerca singola per consultarli." end
            if ok then log[#log+1]="Ricerca: "..(r.title or "").."\n"..table.concat(r.notes or {},"\n").."\n" else log[#log+1]="Errore interno (vedi crash.log).";logger.warn("BookInfo batch:",r) end
            if panel then UIManager:close(panel);panel=nil end
            if i>=#files then finish();return end
            if i%5~=0 then UIManager:scheduleIn(1.2,step);return end
            local pause
            pause=ConfirmBox:new{text="Elaborati "..i.."/"..#files..". Proseguire?",ok_text="Continua",cancel_text="Termina",ok_callback=function() UIManager:scheduleIn(1.2,step) end,cancel_callback=function() stopped=true;finish() end}
            UIManager:show(pause)
        end)
    end
    step()
end
function BookInfoIT:chooseBatch()
    local ButtonDialog=require("ui/widget/buttondialog")
    local root="/mnt/us/documents"
    local home=G_reader_settings and G_reader_settings:readSetting("home_dir")
    if F.safe(home) and lfs.attributes(home,"mode")=="directory" and home:match("^/mnt/us/") then root=home:gsub("/$","") end
    local path=self.options:readSetting("last_batch_dir") or root
    if not F.safe(path) or lfs.attributes(path,"mode")~="directory" or (path~=root and path:sub(1,#root+1)~=root.."/") then path=root end
    local selected={};local selected_count=0;local counts={}
    local function count(dir)
        if not counts[dir] then
            local ok,files,capped,unreadable=pcall(F.scan,dir,lfs)
            if not ok then return "non leggibile" end
            counts[dir]=tostring(#files)..(capped and "+" or "").." libri"..(unreadable>0 and " (parziale)" or "")
        end
        return counts[dir]
    end
    local browse
    browse=function(current,page)
        local ok,dirs,books=pcall(F.list,current,lfs)
        if not ok then message("Cartella non leggibile.");return end
        local items={}
        for _,d in ipairs(dirs) do items[#items+1]={folder=true,name=d.name,path=d.path} end
        for _,b in ipairs(books) do items[#items+1]=b end
        local pages=math.max(1,math.ceil(#items/4));page=math.max(1,math.min(page or 1,pages))
        local dlg;local rows={}
        local function row(label,callback,enabled) return {text=label,enabled=enabled~=false,callback=callback} end
        local function go(p,n) UIManager:close(dlg);browse(p,n) end
        rows[#rows+1]={row("Usa questa cartella · "..count(current),function() UIManager:close(dlg);self:batchFolder(current) end)}
        if current~=root then rows[#rows+1]={row("Cartella superiore",function() go(current:match("^(.*)/[^/]+$") or root,1) end)} end
        for i=(page-1)*4+1,math.min(page*4,#items) do
            local item=items[i]
            if item.folder then
                rows[#rows+1]={row(P.short(item.name,40).."  ›  "..count(item.path),function() go(item.path,1) end)}
            else
                rows[#rows+1]={row((selected[item.path] and "[x] " or "[ ] ")..P.short(item.name,50),function()
                    if selected[item.path] then selected[item.path]=nil;selected_count=selected_count-1
                    elseif selected_count<F.limit then selected[item.path]=true;selected_count=selected_count+1
                    else message("Massimo 100 libri selezionati.");return end
                    go(current,page)
                end)}
            end
        end
        rows[#rows+1]={row("‹",function() go(current,page-1) end,page>1),row(page.." / "..pages,function()end,false),row("›",function() go(current,page+1) end,page<pages)}
        rows[#rows+1]={row("Cerca nei selezionati ("..selected_count..")",function()
            local list={};for f in pairs(selected) do if file_ok(f) then list[#list+1]=f end end;table.sort(list)
            UIManager:close(dlg);self:batchFiles(list)
        end,selected_count>0)}
        rows[#rows+1]={row("Annulla",function() UIManager:close(dlg) end)}
        dlg=ButtonDialog:new{title="BookInfo IT · Cartella\n"..P.short(current:match("[^/]+$") or current,65).."\n"..#dirs.." cartelle · "..#books.." libri qui\nTocca un file per selezionarlo",buttons=rows}
        UIManager:show(dlg)
    end
    browse(path,1)
end
-- Reset only the query preference for this local file. Keep any already verified
-- cache and metadata intact. A durable marker prevents a cached older manual
-- result from silently reinstating its old URL on Aggiorna / later reopening.
function BookInfoIT:useAutomaticQuery(file,refresh)
    if not file_ok(file) then message("File non disponibile.");return end
    local book=self:book(file)
    if not book or not book.title or book.title=="" then message("Titolo locale non disponibile.");return end
    local queries=self.options:readSetting("manual_queries",{}) or {}
    queries=type(queries)=="table" and copy(queries) or {}
    queries[file]=nil
    local automatic=self.options:readSetting("automatic_queries",{}) or {}
    automatic=type(automatic)=="table" and copy(automatic) or {}
    automatic[file]=true
    self.options:saveSetting("manual_queries",queries)
    self.options:saveSetting("automatic_queries",automatic);self.options:flush()
    book.force_refresh=true;self:search(file,book,refresh)
end
function BookInfoIT:editQuery(file,book,refresh)
    local Multi=require("ui/widget/multiinputdialog")
    local function show(fields,is_url)
        local dlg
        local function submit()
            local v=dlg:getFields()
            if not is_url then
                local title=P.clean(v[1])
                if title=="" then message("Inserisci un titolo.");return end
                local isbn=P.clean(v[3]):gsub("[^%dXx]",""):upper()
                if isbn~="" and #isbn~=10 and #isbn~=13 then message("ISBN: 10 o 13 caratteri, oppure lascia vuoto.");return end
                fields.title=title;fields.author=P.clean(v[2]);fields.isbn=isbn;UIManager:close(dlg);show(fields,true)
            else
                local plot=P.clean(v[1]);local vote=P.clean(v[2])
                if plot~="" and not P.validPlotURL(plot) then message("Link trama non valido: usa una scheda HTTPS supportata.");return end
                if vote~="" and not (P.goodreadsURL(vote) or P.roundupURL(vote)) then message("Link voto non valido: usa Goodreads o Comic Book RoundUp.");return end
                fields.anime_url=plot~="" and plot or nil;fields.manual_rating_url=vote~="" and vote or nil
                local localbook=self:book(file)
                fields.title=I.withLocalVolume(file,localbook.title,fields.title,P)
                fields.explicit_query=true;fields.manga=P.isManga(file);fields.comic=P.isComic(file);fields.american=P.isAmericanComic(file)
                local queries=self.options:readSetting("manual_queries",{}) or {}
                if type(queries)~="table" then queries={} end
                queries[file]={title=fields.title,author=fields.author,isbn=fields.isbn,anime_url=fields.anime_url,manual_rating_url=fields.manual_rating_url,explicit_query=true,manga=fields.manga,comic=fields.comic,american=fields.american}
                self.options:saveSetting("manual_queries",queries)
                local automatic=self.options:readSetting("automatic_queries",{})
                if type(automatic)=="table" and automatic[file] then automatic=copy(automatic);automatic[file]=nil;self.options:saveSetting("automatic_queries",automatic) end
                self.options:flush()
                UIManager:close(dlg);self:search(file,fields,refresh)
            end
        end
        local buttons={{{text=is_url and "Indietro" or "Annulla",callback=function()
            if is_url then local values=dlg:getFields();fields.anime_url=values[1];fields.manual_rating_url=values[2] end
            UIManager:close(dlg);if is_url then show(fields,false) end
        end},{text=is_url and "Cerca" or "Avanti",callback=submit}}}
        if not is_url then
            buttons[#buttons+1]={{text="Usa ricerca automatica",callback=function()
                UIManager:close(dlg)
                UIManager:show(ConfirmBox:new{text="Ripristinare la ricerca automatica solo per questo libro? Titolo e URL manuali non saranno più usati. Cache e metadati salvati restano invariati.",ok_text="Cerca",ok_callback=function() self:useAutomaticQuery(file,refresh) end})
            end}}
        end
        dlg=Multi:new{title=is_url and "Ricerca manuale · Fonti (2/2)" or "Ricerca manuale · Identità (1/2)",fields=is_url and {
            {text=fields.anime_url or "",description="Link trama (facoltativo)"},
            {text=fields.manual_rating_url or "",description="Link voto (facoltativo)"}
        } or {
            {text=fields.title or "",description="Titolo di ricerca"},
            {text=fields.author or "",description="Autore (facoltativo)"},
            {text=fields.isbn or "",description="ISBN (facoltativo)"}
        },buttons=buttons}
        UIManager:show(dlg);dlg:onShowKeyboard(true)
    end
    show(copy(book),false)
end
function BookInfoIT:open(file,props,refresh)
    if not file_ok(file) then message("Nessun libro selezionato. Apri un libro o scegli un file."); return end
    local r=self:getCached(file)
    if r then
        local ok,online=pcall(function() return NetworkMgr:isConnected() end)
        local failure=self.failures and (self.failures:readSetting("entries",{}) or {})[file]
        local recent=failure and failure.at and os.time()-failure.at<120
        -- No new Wi-Fi prompt for an existing cached book. Retry incomplete cache once per session when already connected.
        -- An identified comic is a valid partial result. Do not start a slow
        -- search just because ratings/credits are absent; Aggiorna remains explicit.
        local verified_issue=V.anthologyVerified(r) or (P.comicsURL(r.comic_identity_url) and type(r.display_title)=="string" and r.display_title~="")
        if ok and online and not verified_issue and not recent and not self.auto_attempted[file] and (not r.description or not r.rating or not r.author or r.author=="") then local q=self:manualQuery(file) or (r.explicit_query or r.anime_url or r.manual_rating_url) and self:queryFrom(file,r) or self:book(file,props);self:search(file,q,refresh);return end
        self:show(file,r,refresh,"cache");return
    end
    local book=self:manualQuery(file) or self:book(file,props);local shared=S.find(self.entries,file,book,P);if shared then self:store(file,shared);self:show(file,shared,refresh,"shared");return end; self:search(file,book,refresh)
end
function BookInfoIT:choose(refresh)
    local PathChooser=require("ui/widget/pathchooser")
    UIManager:show(PathChooser:new{select_directory=false,select_file=true,show_files=true,file_filter=F.supported,onConfirm=function(f) UIManager:nextTick(function() self:open(f,nil,refresh) end) end})
end
-- Migration changes BookInfo IT's own settings only. No path chooser can
-- move books: the user first transfers them, then explicitly confirms a plan.
function BookInfoIT:loadMigrationStore()
    if not self.migration then
        local ok,store=pcall(function()
            return LuaSettings:open(DataStorage:getSettingsDir().."/bookinfoit_migration.lua")
        end)
        if not ok or not store then return false end
        self.migration=store
    end
    return true
end
function BookInfoIT:migrationStore()
    if self._bookinfoit_closed or self.busy then message("BookInfo IT è occupato. Riprova.");return false end
    if not self:loadMigrationStore() then message("Registro di migrazione non disponibile.");return false end
    return true
end
function BookInfoIT:migrationReport()
    if not self:migrationStore() then return end
    local ok,report,err=pcall(Migration.report,self,lfs)
    if not ok or not report then message(ok and err or "Dettaglio migrazione non disponibile.");return end
    UIManager:show(TextViewer:new{title="BookInfo IT · Dettaglio ultima migrazione",text=report})
end
local function migrationSaver(settings,data)
    Migration.atomicReplace(settings,data,LuaSettings,lfs)
end
function BookInfoIT:migrationPreview(source,target)
    if not self:migrationStore() then return end
    local prev,why=Migration.journal(self)
    if why then message(why);return end
    if prev and prev.phase=="pending" then message("Migrazione interrotta. Usa 'Annulla ultima migrazione' prima di riprovare.");return end
    local maps,err=Migration.maps(self)
    if not maps then message(err);return end
    local plan,err2=Migration.plan(maps,source,target,lfs)
    if not plan then message(err2);return end
    local summary=string.format("Da: %s\nA: %s\n\nAssociazioni nell'origine: %d\nDa copiare: %d (cache: %d; preferenze: %d)\nGià presenti: %d\nConflitti: %d\nFile assenti nella destinazione: %d\nOriginali ancora presenti: %d\nPercorsi non sicuri o non leggibili: %d",
        plan.source,plan.target,plan.found,plan.ready,plan.cached,plan.preferences,plan.already,plan.conflict,plan.missing,plan.source_present,plan.unsafe)
    if plan.ready==0 then
        UIManager:show(TextViewer:new{title="BookInfo IT · Analisi migrazione",text=summary.."\n\nNessun dato modificato. Se necessario, sposta i file mantenendo le sottocartelle e i nomi originali.\n"..Migration.planDetails(plan)})
        return
    end
    local warn=prev and prev.phase=="complete" and "\nIl ripristino riguarderà solo questa nuova migrazione." or ""
    UIManager:show(ConfirmBox:new{
        text=summary.."\n\nCopiare solo i dati dei file già spostati, con identico percorso relativo? Verifica che siano gli stessi libri. Nessuna ricerca online; originali della cache conservati."..warn,
        ok_text="Migra",cancel_text="Annulla",
        ok_callback=function()
            if not self:migrationStore() then return end
            self.busy=true
            local ok,result,msg=pcall(Migration.apply,self,plan,lfs,migrationSaver)
            self.busy=false
            if not ok then message("Migrazione non completata. Verifica spazio libero e usa 'Annulla ultima migrazione' se necessario.");return end
            if not result then message(msg);return end
            UIManager:show(TextViewer:new{title="BookInfo IT · Migrazione completata",text=string.format("Libri migrati: %d\nSchede in cache: %d\nPreferenze di ricerca: %d\n\nNessun libro o metadato modificato. Nessuna richiesta Internet. Le associazioni originali sono conservate.\nApri Voto e trama dei libri nella nuova cartella con Wi-Fi spento.\n\nPer annullare, usa Annulla ultima migrazione.",result.copied,result.cached,result.preferences).."\n\nPer il dettaglio nominativo e i file saltati, usa Dettaglio ultima migrazione nel menu."})
        end,
    })
end
function BookInfoIT:migrationCustom()
    if not self:migrationStore() then return end
    local Multi=require("ui/widget/multiinputdialog")
    local dlg
    dlg=Multi:new{title="BookInfo IT · Cartelle migrazione",fields={
        {text="/mnt/us/documents",description="Cartella di origine (vecchia)"},
        {text="/mnt/us/libri",description="Cartella di destinazione (nuova)"},
    },buttons={{{text="Annulla",callback=function() UIManager:close(dlg) end},
        {text="Analizza",callback=function()
            local v=dlg:getFields();UIManager:close(dlg);self:migrationPreview(v[1],v[2])
        end}}}}
    UIManager:show(dlg);dlg:onShowKeyboard(true)
end
function BookInfoIT:migrationUndo()
    if not self:migrationStore() then return end
    local plan,err=Migration.undoPlan(self)
    if not plan then message(err);return end
    UIManager:show(ConfirmBox:new{
        text=string.format("Annullare l'ultima migrazione?\nAssociazioni rimovibili: %d\nModificate o senza originale identico (conservate): %d\nGià assenti: %d\n\nVerranno rimosse solo le copie ancora identiche; nessun libro, dato originale o risultato aggiornato sarà eliminato.",#plan.ready,plan.skip,plan.absent),
        ok_text="Ripristina",cancel_text="Annulla",
        ok_callback=function()
            if not self:migrationStore() then return end
            self.busy=true
            local ok,result,msg=pcall(Migration.undo,self,plan,migrationSaver)
            self.busy=false
            if not ok then message("Ripristino non completato. Verifica lo spazio libero e riprova.");return end
            if not result then message(msg);return end
            message(string.format("Ripristino completato. Copie rimosse: %d. Dati modificati conservati: %d. Già assenti: %d.",result.removed,result.skipped,result.absent))
        end,
    })
end
function BookInfoIT:addToMainMenu(menu_items)
    menu_items.bookinfoit={text="Voto e trama (IT)",sorting_hint="tools",sub_item_table={
        {text="Libro corrente / ultimo aperto",callback=function() local f=self:current(); if f then self:open(f) else self:choose() end end},
        {text="Scegli un libro",callback=function() self:choose() end},
        {text="Ricerca multipla / seleziona libri",callback=function() self:chooseBatch() end},
        {text="Hardcover: configura / disattiva",callback=function() self:configureHardcover() end},
        {text="Migra cache / cambio cartella",sub_item_table={
            {text="documents → libri",callback=function() self:migrationPreview("/mnt/us/documents","/mnt/us/libri") end},
            {text="Altri percorsi",callback=function() self:migrationCustom() end},
            {text="Annulla ultima migrazione",callback=function() self:migrationUndo() end},
            {text="Dettaglio ultima migrazione",callback=function() self:migrationReport() end},
        }},
        {text="Svuota cache BookInfo IT",callback=function() UIManager:show(ConfirmBox:new{text="Eliminare solo la cache dei voti e delle trame? I metadati già salvati resteranno invariati.",ok_callback=function() self.entries={}; self.discovery_cache=R.discovery(); self.cache:saveSetting("entries",{}); self.cache:flush(); message("Cache svuotata.") end}) end}
    }}
end
return BookInfoIT
