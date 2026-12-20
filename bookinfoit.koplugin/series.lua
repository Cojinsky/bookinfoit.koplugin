-- SPDX-License-Identifier: GPL-3.0-only
-- Reuses only locally saved, complete AnimeClick SERIES data. No AniList persistence.
-- Identity bound to exact series and parent folder or known author; no file changes.
local M={}
local function parent(f) return f:match('^(.*)/[^/]+$') or '' end
local function volume(t,P) return P.seriesTitle(t)~=t end
function M.find(entries,file,book,P)
    if not book.manga or book.explicit_query or book.force_refresh or book.anime_url or book.manual_rating_url or not volume(book.title,P) then return end
    local old=entries[file];if old and (old.rating or old.description or old.excerpt or old.anime_url or old.manual_rating_url) then return end
    local title=P.seriesTitle(book.title);local k=P.seriesKey(title);local found,found_samefolder,ambiguous
    for f,r in pairs(entries) do
        if type(f)=='string' and f~=file and type(r)=='table' and type(r.title)=='string' and P.isManga(f) and P.seriesKey(P.seriesTitle(r.title))==k and r.rating_source=='AnimeClick (serie)' and r.description_source=='AnimeClick (serie)' and P.animeURL(r.rating_url) and r.rating_url==r.description_url and type(r.rating)=='number' and r.rating>0 and r.rating<=5 and tonumber(r.count) and tonumber(r.count)>0 and type(r.description)=='string' and r.description~='' and type(r.author)=='string' and r.author~='' and not P.key(r.author):find(' shoten ',1,true) and not P.key(r.author):find(' publishing ',1,true) then
            local samefolder=parent(f)==parent(file) and P.seriesKey(parent(file):match('[^/]+$') or '')==k
            local sameauthor=book.author and book.author~='' and P.key(book.author)==P.key(r.author)
            if (samefolder or sameauthor) and (not book.author or book.author=='' or sameauthor) then
                if found and found.rating_url~=r.rating_url then ambiguous=true end
                if found and P.key(found.author)~=P.key(r.author) then ambiguous=true end
                if not found or (r.at or 0)>(found.at or 0) then found=r;found_samefolder=samefolder end
            end
        end
    end
    if not found or ambiguous then return end
    local source=found.author_source
    -- A manual author must never be relabelled as verified AnimeClick staff.
    if found_samefolder and ((not source and found.explicit_query) or source=='Ricerca manuale (utente)' or source=='Ricerca manuale (altro volume)') then source='Ricerca manuale (altro volume)' end
    local r={title=book.title,author=found.author,author_source=source,query_author=book.author or '',isbn=book.isbn,at=found.at,series_reused=true,notes={'Cache condivisa: dati della serie AnimeClick riutilizzati; nessuna richiesta online. Voto e trama non specifici del volume.'}}
    if book.identity_note then r.notes[#r.notes+1]=book.identity_note end
    if source=='Ricerca manuale (altro volume)' then r.notes[#r.notes+1]='Autore proveniente dalla ricerca manuale dell’altro volume, non verificato indipendentemente.' end
    for _,k2 in ipairs({'rating','count','rating_source','rating_url','description','description_source','description_url'}) do r[k2]=found[k2] end
    return r
end
return M
