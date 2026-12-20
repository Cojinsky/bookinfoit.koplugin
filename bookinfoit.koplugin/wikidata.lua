-- SPDX-License-Identifier: GPL-3.0-only
-- Generic AnimeClick ID discovery through public Wikidata API (P5849).
-- No bulk downloads; exact label/alias only, final AnimeClick page revalidated.
local M={}
local function tab(x) return type(x)=='table' and x or {} end
local base='https://www.wikidata.org/w/api.php?format=json&maxlag=5&'
local function decode(raw,json)
    if not raw then return nil end
    local ok,d=pcall(json,raw);return ok and type(d)=='table' and not d.error and d or nil
end
function M.lookup(title,fetch,json,P)
    local ids,seen={},{}
    for _,lang in ipairs({'it','en'}) do
        local raw,err=fetch(base..'action=wbsearchentities&language='..lang..'&type=item&limit=10&search='..P.encode(title))
        if not raw then return {},err end
        local d=decode(raw,json);if not d then return {},'risposta Wikidata non valida/maxlag' end
        for _,r in ipairs(tab(d.search)) do if type(r.id)=='string' and r.id:match('^Q%d+$') and not seen[r.id] then ids[#ids+1]=r.id;seen[r.id]=true end end
        if #ids>=10 then break end
    end
    if #ids==0 then return {},'nessuna entità' end
    local raw,err=fetch(base..'action=wbgetentities&props=claims%7Clabels%7Caliases&languages=it%7Cen%7Cja&ids='..P.encode(table.concat(ids,'|')))
    if not raw then return {},err end
    local d=decode(raw,json);if not d then return {},'risposta Wikidata non valida/maxlag' end
    local out,known={},{}
    for _,id in ipairs(ids) do
        local e=tab(tab(d.entities)[id]);local exact=false
        for _,v in pairs(tab(e.labels)) do if P.key(v.value)==P.key(title) then exact=true end end
        for _,a in pairs(tab(e.aliases)) do for _,v in ipairs(tab(a)) do if P.key(v.value)==P.key(title) then exact=true end end end
        if exact then
            for _,c in ipairs(tab(tab(e.claims).P5849)) do
                local v=c.mainsnak and c.mainsnak.datavalue and c.mainsnak.datavalue.value
                if c.rank~='deprecated' and type(v)=='string' and v:match('^%d+$') and #v<=10 and not known[v] then known[v]=true;out[#out+1]='https://www.animeclick.it/manga/'..v..'/_' end
            end
        end
    end
    if #out>1 then return {},'più ID AnimeClick compatibili; ricerca manuale consigliata' end
    return out,#out==1 and 'ID AnimeClick P5849 verificabile' or 'nessun ID AnimeClick esatto'
end
return M
