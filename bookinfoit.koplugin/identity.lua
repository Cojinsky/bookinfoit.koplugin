-- SPDX-License-Identifier: GPL-3.0-only
-- Read-only search identity. Never renames books or writes ComicInfo.xml.
local M={}
local function trim(s) return (tostring(s or ''):gsub('^%s+',''):gsub('%s+$',''):gsub('%s+',' ')) end
local function key(s) return trim(s):lower():gsub('[^%w\128-\255]+',' '):gsub('%s+$','') end
function M.xml(raw,P)
    if type(raw)~='string' or #raw>262144 or raw:lower():find('<!doctype',1,true) or raw:lower():find('<!entity',1,true) then return {} end
    local function get(n) return P.clean(raw:match('<'..n..'%s*>(.-)</'..n..'>') or '') end
    return {title=get('Title'),series=get('Series'),number=get('Number'),writer=get('Writer'),isbn=get('GTIN'),web=get('Web')}
end
function M.read(file,P)
    if not file:lower():match('%.cb[rz]$') then return {} end
    local arc;local ok,r=pcall(function()
        arc=require('ffi/archiver').Reader:new(); if not arc:open(file) then return {} end
        for entry in arc:iterate() do
            if entry.mode=='file' and type(entry.path)=='string' and (entry.path:lower():match('^%./comicinfo%.xml$') or entry.path:lower()=='comicinfo.xml') then
                if not tonumber(entry.size) or tonumber(entry.size)>262144 then return {} end
                return M.xml(arc:extractToMemory(entry.path),P)
            end
        end
        return {}
    end)
    if arc then pcall(arc.close,arc) end
    return ok and r or {}
end
function M.normalize(file,title,author,xml,P)
    xml=xml or {};local t=trim(title);local a=trim(author);local manga=P.isManga(file)
    if not manga then
        if P.isComic(file) then
            local stem=(file:match('[^/]+$') or file):gsub('%.[^%.]+$','')
            local normalized,note=P.comicFilename(stem)
            if note then
                -- Historical Disney archive names contain no episode subtitle.
                -- Do not use the filename's issue if embedded identity conflicts.
                if normalized:find("(Disney Italia)",1,true) or note:find("suffisso tecnico escluso",1,true) then
                    local series,issue=P.comicIssue(P.cleanComicTitle(normalized))
                    local xs,xn=trim(xml.series),trim(xml.number)
                    if (xs~="" and P.key(xs)~=P.key(series)) or (xn~="" and (not xn:match("^%d+$") or tonumber(xn)~=issue)) then
                        return t,a,"Identità fumetto: nome file e ComicInfo non concordano; mantenuto il titolo dei metadati."
                    end
                end
                if t=='' or key(t)==key(stem) or key(t)==key((file:match('[^/]+$') or file)) then
                    return normalized,a,note
                end
                -- A saved short title can omit the edition hints needed to verify
                -- a sparse catalogue entry. Recover them ONLY if the metadata
                -- title equals the stripped filename identity (case/space only).
                -- No fuzzy match, no overwrite of explicitly supplied qualifiers.
                local clean=P.cleanComicTitle(normalized)
                if clean~=normalized and not P.issueDate(normalized) and trim(t):lower()==trim(clean):lower() then
                    return normalized,a,'Identità fumetto: dati editoriali recuperati dal nome originale, coerenti con il titolo dei metadati; scheda da verificare.'
                end
                -- ComicInfo/KOReader often exposes just the episode title.
                -- A structured filename can supply the missing series and
                -- issue, but only when that episode matches exactly (ignoring
                -- case and whitespace) and ComicInfo does not contradict it.
                local series,issue,episode=P.comicIssue(clean)
                local function same(x,y) return trim(x):lower()==trim(y):lower() end
                local dated_equivalent=false
                if P.issueDate(normalized) then
                    local ts,tn,te=P.comicIssue(t)
                    dated_equivalent=ts and tn==issue and same(ts,series) and same(te,episode)
                end
                if series and issue and episode and episode~='' and clean:match('%s+#%s*%d+%s*|%s*%S')
                    and (same(t,episode) or dated_equivalent) then
                    local xmlseries,xmlnumber,xmltitle=trim(xml.series),trim(xml.number),trim(xml.title)
                    local conflict=(xmlseries~='' and not same(xmlseries,series))
                        or (xmlnumber~='' and (not xmlnumber:match('^%d+$') or tonumber(xmlnumber)~=issue))
                        or (xmltitle~='' and not same(xmltitle,episode) and not same(xmltitle,clean)
                            and not same(xmltitle,normalized) and not same(xmltitle,stem)
                            and not (dated_equivalent and same(xmltitle,t)))
                    if conflict then
                        -- A leading ø/Ø was observed on a real structured CBZ
                        -- filename. It can also be a meaningful series letter:
                        -- never strip it globally. Recover only if the rest of
                        -- the series, the issue, the exact subtitle AND the
                        -- parent folder independently agree with ComicInfo.
                        local marker=series:sub(1,2)
                        local parent=file:match('/([^/]+)/[^/]+$')
                        if (marker=='ø' or marker=='Ø') and parent
                            and xmlseries~='' and same(parent,xmlseries)
                            and same(series:sub(3),xmlseries)
                            and xmlnumber:match('^%d+$') and tonumber(xmlnumber)==issue
                            and xmltitle~='' and same(xmltitle,episode)
                            and normalized:sub(1,2)==marker then
                            local corrected=trim(normalized:sub(3))
                            local cs,cn,ce=P.comicIssue(P.cleanComicTitle(corrected))
                            if cs and same(cs,xmlseries) and cn==issue and same(ce,episode) then
                                return corrected,a,'Identità fumetto: prefisso iniziale ø/Ø ignorato nella sola ricerca; collana, numero, titolo e cartella concordano con ComicInfo; scheda da verificare.'
                            end
                        end
                        return t,a,'Identità fumetto: nome file e ComicInfo non concordano; mantenuto il titolo dei metadati.'
                    end
                    return normalized,a,'Identità fumetto: collana e numero recuperati dal nome file; sottotitolo coerente con i metadati; scheda da verificare.'
                end
            end
        end
        return t,a
    end
    local stem=trim((file:match('[^/]+$') or file):gsub('%.[^%.]+$',''):gsub('_',' '))
    local generic=t=='' or key(t)==key(stem) or key(t)==key((file:match('[^/]+$') or file))
    if generic then t=stem end
    if xml.series and xml.series~='' and generic then t=xml.series;if xml.number and xml.number:match('^%d+$') then t=t..' vol. '..tonumber(xml.number) end end
    if a=='' and xml.writer and xml.writer~='' then a=xml.writer end
    t=t:gsub('_',' '):gsub('^Manga%s+Sun%s+[aA]%d+[nN]%d+%s+',''):gsub('%s+%d%d%d%d%s+%d%d%s+%d%d%s*$','')
    local publisher=false
    for _,p in ipairs({'Panini Comics','Star Comics','Planet Manga','J%-POP','Dynit'}) do local n;t,n=t:gsub('%s+'..p..'%s*$','');publisher=publisher or n>0 end
    local left,right,num=t:match('^(.-)%s+%-%s+(.+)%s+[Vv][Oo][Ll]%.?%s*(%d+)%s*$')
    if left and right:match('^[%a\128-\255][%a\128-\255%s%.%-]+$') and right:find(' ',1,true) and (a=='' or key(a)==key(right)) then t=left..' vol. '..tonumber(num);if a=='' then a=trim(right) end end
    if publisher then t=t:gsub('%s+(%d+)$',function(n) return ' vol. '..tonumber(n) end) end
    -- Bare trailing padded numbers are common in manga filenames. Do not remove
    -- a lone unpadded number unless the containing series agrees.
    t=t:gsub('×','x')
    local stem2,n=t:match('^(.-)%s+(0%d+)$')
    if stem2 and tonumber(n)>0 and tonumber(n)<=999 and not stem2:lower():match('vol%.?$') then t=stem2..' vol. '..tonumber(n) end
    local parent=file:match('/([^/]+)/[^/]+$')
    if parent then local base,num=t:match('^(.-)%s+(%d+)$');if base and tonumber(num)>0 and tonumber(num)<=999 and P.seriesKey(base)==P.seriesKey(parent) then t=base..' vol. '..tonumber(num) end end
    local note
    if parent and key(parent)~='manga' then
        local base=P.seriesTitle(t)
        if P.seriesKey(parent)==P.seriesKey(base) then t=parent..(base~=t and t:sub(#base+1) or '')
        else
            -- Folder is a local identity hint, never a global fuzzy alias.
            -- Only expand numbered comics in an explicitly named Manga tree,
            -- with a subtitle boundary and a matching filename. Respect ComicInfo.
            local short=parent:match('^(.-)%s+%-%s+%S') or parent:match('^(.-):%s+%S') or parent:match('^(.-)%s+–%s+%S')
            local stem_base=P.seriesTitle(stem)
            local number=t:match('[Vv][Oo][Ll]%.?%s*(%d+)%s*$')
            local stem_number=stem:match('(%d+)%s*$')
            if short and #P.clean(short)>2 and file:lower():find('/manga/',1,true)
                and file:lower():match('%.cb[rz]$') and number and stem_number
                and tonumber(number)==tonumber(stem_number)
                and P.key(short)==P.key(base) and P.key(stem_base)==P.key(base)
                and (not xml.series or xml.series=='' or P.seriesKey(xml.series)==P.seriesKey(parent))
                and P.seriesTitle(parent)==parent then
                t=parent..' vol. '..tonumber(number)
                note='Identità: titolo completo ricavato dalla cartella e dal numero del file; scheda da verificare.'
            end
        end
    end
    return trim(t),trim(a),note
end
function M.withLocalVolume(file, localtitle, query, P)
    if not P.isManga(file) or P.seriesTitle(query)~=query then return query end
    local n=(localtitle or ""):match("[Vv][Oo][Ll]%.?%s*(%d+)%s*$")
    if not n then
        local stem=(file:match("[^/]+$") or file):gsub("%.[^%.]+$","")
        local normalized=M.normalize(file,stem,"",{},P)
        n=normalized:match("[Vv][Oo][Ll]%.?%s*(%d+)%s*$")
    end
    if n and tonumber(n)>0 and tonumber(n)<=999 then return query.." vol. "..tonumber(n) end
    return query
end
return M
