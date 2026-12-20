-- SPDX-License-Identifier: GPL-3.0-only
local ok,up=pcall(require,'userpatch')
if not ok or not up.registerPatchPluginFunc then return end
up.registerPatchPluginFunc('bookshelf',function(bs)
    if not bs.registerTokens then return end
    local defs={}
    local labels={biit_line='BookInfo IT: voto completo senza duplicati (Hardcover attivo)',biit_public='BookInfo IT: voto pubblico e fonte',biit_rating='BookInfo IT: voto pubblico numerico',biit_stars='BookInfo IT: stelle pubbliche',biit_count='BookInfo IT: numero votanti',biit_source='BookInfo IT: fonte del voto'}
    for name,label in pairs(labels) do
        local key=name
        defs[key]={description=label,expand=function(book,state)
            local bridge=package.loaded['bookinfoit.bridge'];if not bridge or not bridge.tokenDefinitions then return '' end
            local d=bridge:tokenDefinitions()[key];return d and d.expand(book,state) or ''
        end}
    end
    pcall(bs.registerTokens,bs,'bookinfoit',defs)
end)


-- BookInfo IT: local-file action fallback for Bookshelf 6.6.2 / 6.9.0.
-- These versions collect only FileManager.instance or class dialog rows;
-- when a Reader remains parked below the shelf, that instance can be nil.
-- Do not populate FileManager's shared class registry or touch other rows.
local function version(bs)
    if type(bs)~="table" or type(bs.path)~="string" then return nil end
    local f=io.open(bs.path.."/_meta.lua","rb")
    if not f then return nil end
    local raw=f:read(4096); f:close()
    return raw and raw:match("version%s*=%s*['\"]([^'\"]+)['\"]")
end
local function installLocalAction()
    -- Never eagerly load the shelf's large widget tree.
    local widget=package.loaded["lib/bookshelf_widget"]
    if type(widget)~="table" or type(widget._fileDialogPluginRows)~="function" then return end
    -- Idempotent. Do not stack wrappers if a later component replaced ours.
    if rawget(widget,"_bookinfoit_action_hook") then return end
    local original=widget._fileDialogPluginRows
    local wrapper=function(w,file,...)
        local rows=original(w,file,...)
        local bridge=package.loaded["bookinfoit.bridge"]
        if type(bridge)~="table" or bridge._bookinfoit_closed
            or type(bridge.buildBookActionRow)~="function" then return rows end
        local ok,result,status=pcall(function()
            -- Keep the exact native row and card ID when already supplied.
            if type(rows)=="table" then
                for _,row in ipairs(rows) do
                    if type(row)=="table" then
                        if row._bs_id=="bookinfoit" then return rows,"registro nativo" end
                        -- Older / unindexed registrations may lack _bs_id.
                        for _,spec in ipairs(row) do
                            if type(spec)=="table" and spec.text=="Voto e trama (IT)" then
                                return rows,"registro nativo"
                            end
                        end
                    end
                end
            elseif rows~=nil then return rows end
            local row=bridge:buildBookActionRow(file,nil)
            if type(row)~="table" or #row~=1 then return rows end
            row._bs_id="bookinfoit"
            local out={}
            if type(rows)=="table" then for i,r in ipairs(rows) do out[i]=r end end
            out[#out+1]=row
            return out,"ripiego BookInfo IT (registro assente)"
        end)
        if ok and status and type(file)=="string" then
            bridge.last_bookshelf_action=bridge.last_bookshelf_action or {}
            bridge.last_bookshelf_action[file]=status
        end
        if ok then return result end
        return rows -- optional failure must never break the book popup
    end
    widget._fileDialogPluginRows=wrapper
    widget._bookinfoit_action_hook=wrapper
end
up.registerPatchPluginFunc("bookshelf",function(bs)
    local ok,v=pcall(version,bs)
    if not ok or (v~="6.6.2" and v~="6.9.0") then return end
    pcall(installLocalAction)
    if type(bs.show)~="function" or rawget(bs,"_bookinfoit_action_show_hook") then return end
    local show=bs.show
    -- Cold startup loads the widget inside show(); after it returns, install
    -- the fallback before the next user tap. Warm shows are idempotent.
    local function afterShow(...)
        pcall(installLocalAction)
        return ...
    end
    local wrapper=function(self,...)
        return afterShow(show(self,...))
    end
    bs.show=wrapper
    bs._bookinfoit_action_show_hook=wrapper
end)
